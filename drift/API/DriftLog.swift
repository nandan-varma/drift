import Foundation
import OSLog

actor FileLogSink {
    static let shared = FileLogSink()

    private let fileURL: URL
    private var handle: FileHandle?
    private let maxBytes = 10_000_000
    private let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("drift", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("drift.log")
        Self.rotateIfNeeded(fileURL: fileURL, maxBytes: maxBytes)
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: fileURL)
        handle?.seekToEndOfFile()
    }

    func write(category: String, level: OSLogType, message: String) {
        let levelStr: String
        switch level {
        case .debug: levelStr = "DEBUG"
        case .info: levelStr = "INFO"
        case .error, .fault: levelStr = "ERROR"
        default: levelStr = "WARN"
        }
        let line = "\(dateFormatter.string(from: Date())) [\(levelStr)] [\(category)] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        handle?.write(data)
    }

    func currentLogPath() -> String { fileURL.path }

    private static func rotateIfNeeded(fileURL: URL, maxBytes: Int) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = attrs[.size] as? Int, size > maxBytes else { return }
        let rotated = fileURL.deletingLastPathComponent().appendingPathComponent("drift.1.log")
        try? FileManager.default.removeItem(at: rotated)
        try? FileManager.default.moveItem(at: fileURL, to: rotated)
    }
}

struct DriftLogChannel {
    let logger: Logger
    let category: String

    init(category: String) {
        self.category = category
        self.logger = Logger(subsystem: "com.nandanvarma.drift", category: category)
    }

    func debug(_ message: String) { emit(message, level: .debug) }
    func info(_ message: String) { emit(message, level: .info) }
    func warning(_ message: String) { emit(message, level: .default) }
    func error(_ message: String) { emit(message, level: .error) }

    private func emit(_ message: String, level: OSLogType) {
        logger.log(level: level, "\(message, privacy: .private)")
        Task { await FileLogSink.shared.write(category: category, level: level, message: message) }
    }
}

enum DriftLog {
    static let api = DriftLogChannel(category: "APIClient")
    static let ytdlp = DriftLogChannel(category: "YtDlpBridge")
    static let health = DriftLogChannel(category: "InstanceHealth")
    static let cache = DriftLogChannel(category: "APICache")

    static var logFilePath: String {
        get async { await FileLogSink.shared.currentLogPath() }
    }

    static func timed<T>(_ channel: DriftLogChannel, _ label: String, _ body: () async throws -> T) async throws -> T {
        let start = DispatchTime.now()
        func elapsedMs() -> String {
            String(format: "%.1f", Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000)
        }
        do {
            let result = try await body()
            channel.info("\(label) OK (\(elapsedMs())ms)")
            return result
        } catch {
            channel.warning("\(label) FAILED (\(elapsedMs())ms): \(error.localizedDescription)")
            throw error
        }
    }
}
