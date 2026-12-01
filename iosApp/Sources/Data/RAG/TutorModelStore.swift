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
        let isWeight: Bool
    }

    static let revision = "8b403126fc14f14cfc99bb4cfa72ecbc129ea677"
    private static let files: [ModelFile] = [
        .init(name: "config.json", size: 784, digest: "d2741b5d6d48fa6f2ada841a2d6deb8a20137e5f", isWeight: false),
        .init(name: "tokenizer.json", size: 7031673, digest: "d24314ef7f0afd1b678c2e24c767e19f24f86b0e", isWeight: false),
        .init(name: "tokenizer_config.json", size: 7308, digest: "482ccbc1096b0e9400e86e33f189681c2aebdab9", isWeight: false),
        .init(name: "model.safetensors", size: 868628559, digest: "0979f33d1bc58afcf696d13f57977644e7b11a6f0eec3e631d8e9463d18c0717", isWeight: true)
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
                let source = URL(string: "https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit/resolve/\(Self.revision)/\(file.name)")!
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
                if file.isWeight {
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

    private static func downloadFile(
        from source: URL,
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
                let task = session.downloadTask(with: source)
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
        if !file.isWeight {
            sha1.update(data: Data("blob \(file.size)\0".utf8))
        }
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            if file.isWeight { sha256.update(data: data) } else { sha1.update(data: data) }
        }
        let digest = file.isWeight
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
        guard let response = downloadTask.response as? HTTPURLResponse, response.statusCode == 200 else {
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
