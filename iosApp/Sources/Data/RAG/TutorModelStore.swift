import CryptoKit
import Foundation

actor TutorModelStore {
    private struct ModelFile: Sendable {
        let name: String
        let size: Int64
        let digest: String
        let isWeight: Bool
    }

    private static let revision = "8b403126fc14f14cfc99bb4cfa72ecbc129ea677"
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
            case .invalidResponse(let name): "The server could not provide \(name)."
            case .invalidFile(let name): "The downloaded file \(name) failed verification."
            case .notInstalled: "The AI tutor model is not installed."
            case .installationInProgress: "An AI tutor download is already in progress."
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

    func install() async throws {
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
            for file in Self.files {
                try Task.checkCancellation()
                let source = URL(string: "https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit/resolve/\(Self.revision)/\(file.name)")!
                let (temporary, response) = try await URLSession.shared.download(from: source)
                guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
                    throw StoreError.invalidResponse(file.name)
                }
                let destination = staging.appendingPathComponent(file.name)
                try manager.moveItem(at: temporary, to: destination)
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
            try manager.removeItem(at: staging)
            throw error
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
