#if RAG_DIAGNOSTICS
import Darwin
import Foundation
import Metal
import os

final class DiagnosticLog: @unchecked Sendable {
    static let shared = DiagnosticLog()

    private static let pathLock = NSLock()
    private nonisolated(unsafe) static var crashLogPath: UnsafeMutablePointer<CChar>?

    let fileURL: URL
    private let maxBytes = 256 * 1024
    private let lock = NSLock()
    private let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private var handlersInstalled = false

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("tutor-diagnostic-log.txt")
    }

    func installCrashHandlers() {
        lock.lock()
        let shouldInstall = !handlersInstalled
        handlersInstalled = true
        lock.unlock()
        guard shouldInstall else { return }

        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        Self.pathLock.lock()
        if let previous = Self.crashLogPath {
            free(previous)
        }
        Self.crashLogPath = strdup(fileURL.path)
        Self.pathLock.unlock()

        NSSetUncaughtExceptionHandler { exception in
            DiagnosticLog.shared.record(
                "UNCAUGHT_NS_EXCEPTION name=\(exception.name.rawValue) reason=\(exception.reason ?? "nil")",
                includeTelemetry: true
            )
        }

        for sig in [SIGABRT, SIGILL, SIGSEGV, SIGBUS, SIGTRAP] {
            var action = sigaction()
            action.__sigaction_u.__sa_handler = diagnosticSignalHandler
            sigemptyset(&action.sa_mask)
            action.sa_flags = SA_RESETHAND
            sigaction(sig, &action, nil)
        }
    }

    func record(_ message: String, includeTelemetry: Bool = false) {
        let timestamp = lock.withLock { formatter.string(from: Date()) }
        let suffix = includeTelemetry ? " | \(Self.deviceTelemetry())" : ""
        let line = "[\(timestamp)] \(message)\(suffix)\n"
        guard let data = line.data(using: .utf8) else { return }

        lock.lock()
        defer { lock.unlock() }
        do {
            let manager = FileManager.default
            try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !manager.fileExists(atPath: fileURL.path) {
                manager.createFile(atPath: fileURL.path, contents: nil)
            }
            let attributes = try? manager.attributesOfItem(atPath: fileURL.path)
            if let size = (attributes?[.size] as? NSNumber)?.intValue, size > maxBytes,
               let existing = try? Data(contentsOf: fileURL), existing.count > maxBytes / 2 {
                let tail = Data(existing.suffix(maxBytes / 2))
                try tail.write(to: fileURL, options: .atomic)
            }
            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
            try handle.synchronize()
        } catch {
            // Avoid secondary crashes while recording diagnostic logs.
        }
    }

    func readText() -> String {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func tail(lines limit: Int = 40) -> String {
        let content = readText()
        guard !content.isEmpty else { return "" }
        let lines = content.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.suffix(limit).joined(separator: "\n").trimmingCharacters(in: .newlines)
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: fileURL)
    }

    fileprivate static func writeSignalSync(_ signalCode: Int32) {
        guard let path = crashLogPath else { return }
        let fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard fd >= 0 else { return }
        let text: StaticString = switch signalCode {
        case SIGABRT: "\n[CRASH_SIGNAL] SIGABRT\n"
        case SIGILL: "\n[CRASH_SIGNAL] SIGILL\n"
        case SIGSEGV: "\n[CRASH_SIGNAL] SIGSEGV\n"
        case SIGBUS: "\n[CRASH_SIGNAL] SIGBUS\n"
        case SIGTRAP: "\n[CRASH_SIGNAL] SIGTRAP\n"
        default: "\n[CRASH_SIGNAL] UNKNOWN\n"
        }
        text.withUTF8Buffer { buffer in
            if let base = buffer.baseAddress {
                _ = write(fd, base, buffer.count)
            }
        }
        fsync(fd)
        close(fd)
    }

    static func deviceTelemetry() -> String {
        var parts: [String] = []
        parts.append("device=\(machineIdentifier())")
        parts.append("ramMB=\(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))")
        if let footprint = physFootprintBytes() {
            parts.append("footprintMB=\(footprint / (1024 * 1024))")
        }
        if let resident = residentBytes() {
            parts.append("residentMB=\(resident / (1024 * 1024))")
        }
        #if os(iOS) && !targetEnvironment(simulator)
        let available = os_proc_available_memory()
        parts.append("availMB=\(available / (1024 * 1024))")
        #endif
        parts.append("thermal=\(thermalName(ProcessInfo.processInfo.thermalState))")
        if let device = MTLCreateSystemDefaultDevice() {
            parts.append("gpu=\(device.architecture.name)")
            parts.append("apple5=\(device.supportsFamily(.apple5))")
            parts.append("apple6=\(device.supportsFamily(.apple6))")
            parts.append("apple7=\(device.supportsFamily(.apple7))")
            parts.append("recMaxWSMB=\(device.recommendedMaxWorkingSetSize / (1024 * 1024))")
        } else {
            parts.append("gpu=none")
        }
        return parts.joined(separator: " ")
    }

    private static func machineIdentifier() -> String {
        var info = utsname()
        guard uname(&info) == 0 else { return "unavailable" }
        let capacity = MemoryLayout.size(ofValue: info.machine)
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: capacity) { String(cString: $0) }
        }
    }

    private static func physFootprintBytes() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : nil
    }

    private static func residentBytes() -> UInt64? {
        var info = mach_task_basic_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : nil
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }
}

private func diagnosticSignalHandler(_ signalCode: Int32) {
    DiagnosticLog.writeSignalSync(signalCode)
    raise(signalCode)
}
#endif
