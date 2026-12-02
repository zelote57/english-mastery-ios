import CryptoKit
import Foundation
import os

struct DownloadProgressThrottle: Sendable {
    private let totalBytes: Int64
    private let minByteStep: Int64
    private var lastReportedBytes: Int64 = 0

    init(totalBytes: Int64, minByteStep: Int64 = 262_144) {
        self.totalBytes = totalBytes
        self.minByteStep = max(1, minByteStep)
    }

    mutating func nextFraction(forWrittenBytes written: Int64) -> Double? {
        guard totalBytes > 0 else { return nil }
        let clamped = max(0, min(written, totalBytes))
        let delta = clamped - lastReportedBytes
        guard clamped == totalBytes || delta >= minByteStep else { return nil }
        lastReportedBytes = clamped
        return Double(clamped) / Double(totalBytes)
    }
}

actor TutorModelStore {
    private struct ModelFile: Sendable {
        let name: String
        let size: Int64
        let digest: String
        let usesSHA256: Bool
    }

    static let revision = "7f0dc925e0d0afb0322d96f9255cfddf2ba5636e"
    private static let files: [ModelFile] = [
        .init(name: "config.json", size: 1122, digest: "b1609c2927636476bf9024d7ec17ad8b8bfc68ab", usesSHA256: false),
        .init(name: "tokenizer.json", size: 17209920, digest: "6b9e4e7fb171f92fd137b777cc2714bf87d11576700a1dcd7a399e7bbe39537b", usesSHA256: true),
        .init(name: "tokenizer_config.json", size: 54558, digest: "6568c91f9cdd35e8ac07b8ff0c201f7e835affc8", usesSHA256: false),
        .init(name: "model.safetensors", size: 1807496278, digest: "d75e1ee0ea653cc5b76191ec934c7c0d568e94d4e47846619f1f4bc715b7b265", usesSHA256: true)
    ]

    enum StoreError: LocalizedError {
        case invalidResponse(String)
        case invalidFile(String)
        case notInstalled
        case installationInProgress

        var errorDescription: String? {
            switch self {
            case .invalidResponse(let name): "El servidor no pudo entregar \(name)."
            case .invalidFile(let name): "El archivo \(name) no pasó la verificación."
            case .notInstalled: "El modelo del tutor de IA no está instalado."
            case .installationInProgress: "Ya hay una descarga del tutor en curso."
            }
        }
    }

    private let root: URL
    private var installing = false

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TutorModel", isDirectory: true)
    }

    func installedDirectory() throws -> URL {
        let directory = root.appendingPathComponent(Self.revision, isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("verified").path) else {
            throw StoreError.notInstalled
        }
        for file in Self.files {
            let url = directory.appendingPathComponent(file.name)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard (attributes[.size] as? NSNumber)?.int64Value == file.size else {
                throw StoreError.invalidFile(file.name)
            }
        }
        return directory
    }

    func install(progress: @escaping @Sendable (Double?) -> Void) async throws {
        guard !installing else { throw StoreError.installationInProgress }
        installing = true
        defer { installing = false }
        let manager = FileManager.default
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        var excluded = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try excluded.setResourceValues(values)
        let staging = root.appendingPathComponent("download-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            let total = Self.files.reduce(Int64(0)) { $0 + $1.size }
            var completed: Int64 = 0
            let throttleLock = OSAllocatedUnfairLock(
                initialState: DownloadProgressThrottle(totalBytes: total, minByteStep: max(262_144, total / 200))
            )
            for file in Self.files {
                try Task.checkCancellation()
                let source = URL(string: "https://huggingface.co/mlx-community/Llama-3.2-3B-Instruct-4bit/resolve/\(Self.revision)/\(file.name)")!
                let destination = staging.appendingPathComponent(file.name)
                let offset = completed
                try await Self.downloadFile(from: source, to: destination, fileName: file.name) { written in
                    let fraction = throttleLock.withLock { $0.nextFraction(forWrittenBytes: offset + written) }
                    if let fraction { progress(fraction) }
                }
                completed += file.size
                let totalCompleted = completed
                if let fraction = throttleLock.withLock({ $0.nextFraction(forWrittenBytes: totalCompleted) }) {
                    progress(fraction)
                }
                if file.size >= 100_000_000 {
                    progress(nil)
                }
                try Self.verify(file, at: destination)
            }

            try Task.checkCancellation()
            try Data(Self.revision.utf8).write(to: staging.appendingPathComponent("verified"), options: .atomic)
            let final = root.appendingPathComponent(Self.revision, isDirectory: true)
            if manager.fileExists(atPath: final.path) {
                try manager.removeItem(at: final)
            }

            try manager.moveItem(at: staging, to: final)
        } catch {
            try? manager.removeItem(at: staging)
            throw error
        }
    }

    enum DownloadRetryDecision: Equatable, Sendable {
        case retry(useResumeData: Bool)
        case fail
    }

    static func retryDecision(
        for error: Error,
        attempt: Int,
        maxAttempts: Int = 3,
        hadResumeData: Bool
    ) -> DownloadRetryDecision {
        guard attempt + 1 < maxAttempts, !(error is CancellationError) else { return .fail }
        if case StoreError.invalidResponse = error, hadResumeData {
            return .retry(useResumeData: false)
        }
        guard let urlError = error as? URLError else { return .fail }
        switch urlError.code {
        case .networkConnectionLost, .timedOut, .cannotConnectToHost, .dnsLookupFailed, .resourceUnavailable:
            return .retry(useResumeData: true)
        default:
            return .fail
        }
    }

    private static func downloadFile(
        from source: URL,
        to destination: URL,
        fileName: String,
        onWritten: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let maxAttempts = 3
        var resumeData: Data?
        for attempt in 0..<maxAttempts {
            try Task.checkCancellation()
            let usedResumeData = resumeData != nil
            do {
                try await downloadAttempt(
                    from: source,
                    resumeData: resumeData,
                    to: destination,
                    fileName: fileName,
                    onWritten: onWritten
                )
                return
            } catch {
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                switch retryDecision(
                    for: error,
                    attempt: attempt,
                    maxAttempts: maxAttempts,
                    hadResumeData: usedResumeData
                ) {
                case .retry(let useResumeData):
                    resumeData = useResumeData
                        ? ((error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data)
                        : nil
                    try await Task.sleep(for: .milliseconds(1500))
                case .fail:
                    throw error
                }
            }
        }
    }

    private static func downloadAttempt(
        from source: URL,
        resumeData: Data?,
        to destination: URL,
        fileName: String,
        onWritten: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let delegate = TutorDownloadDelegate(destination: destination, fileName: fileName, onWritten: onWritten)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = resumeData.map { session.downloadTask(withResumeData: $0) }
                    ?? session.downloadTask(with: source)
                guard delegate.start(task: task, session: session, continuation: continuation) else {
                    session.invalidateAndCancel()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                task.resume()
            }
        } onCancel: {
            delegate.cancel()
        }
    }

    private static func verify(_ file: ModelFile, at url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard (attributes[.size] as? NSNumber)?.int64Value == file.size else {
            throw StoreError.invalidFile(file.name)
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var sha256 = SHA256()
        var sha1 = Insecure.SHA1()
        if !file.usesSHA256 {
            sha1.update(data: Data("blob \(file.size)\0".utf8))
        }
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            if file.usesSHA256 { sha256.update(data: data) } else { sha1.update(data: data) }
        }
        let digest = file.usesSHA256
            ? sha256.finalize().map { String(format: "%02x", $0) }.joined()
            : sha1.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == file.digest else { throw StoreError.invalidFile(file.name) }
    }
}

private final class TutorDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let fileName: String
    private let onWritten: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var continuation: CheckedContinuation<Void, Error>?
    private var result: Result<Void, Error>?
    private var cancelled = false

    init(destination: URL, fileName: String, onWritten: @escaping @Sendable (Int64) -> Void) {
        self.destination = destination
        self.fileName = fileName
        self.onWritten = onWritten
    }

    func start(
        task: URLSessionDownloadTask,
        session: URLSession,
        continuation: CheckedContinuation<Void, Error>
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { return false }
        self.task = task
        self.session = session
        self.continuation = continuation
        return true
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let taskToCancel = task
        let sessionToCancel = session
        lock.unlock()
        taskToCancel?.cancel()
        sessionToCancel?.invalidateAndCancel()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onWritten(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let response = downloadTask.response as? HTTPURLResponse,
              response.statusCode == 200 || response.statusCode == 206 else {
            lock.lock()
            result = .failure(TutorModelStore.StoreError.invalidResponse(fileName))
            lock.unlock()
            return
        }
        let outcome: Result<Void, Error>
        do {
            let manager = FileManager.default
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.moveItem(at: location, to: destination)
            outcome = .success(())
        } catch {
            outcome = .failure(error)
        }
        lock.lock()
        result = outcome
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        lock.lock()
        let continuationToResume = continuation
        continuation = nil
        self.task = nil
        let sessionToFinish = self.session
        self.session = nil
        let outcome: Result<Void, Error>
        if cancelled {
            outcome = .failure(CancellationError())
        } else if let error {
            outcome = .failure(error)
        } else {
            outcome = result ?? .failure(TutorModelStore.StoreError.invalidResponse(fileName))
        }
        lock.unlock()
        sessionToFinish?.finishTasksAndInvalidate()
        continuationToResume?.resume(with: outcome)
    }
}
