import Foundation

enum YtDlpBridge {
    private static let defaultPaths = ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"]

    static let qualityFormats: [(id: String, label: String, format: String)] = [
        ("best",  "Best available",  "best[protocol=m3u8_native]/best[ext=mp4]/best"),
        ("1080p", "1080p",           "best[protocol=m3u8_native]/best[ext=mp4][height<=1080]/best[height<=1080]"),
        ("720p",  "720p",            "best[protocol=m3u8_native]/best[ext=mp4][height<=720]/best[height<=720]"),
        ("480p",  "480p",            "best[protocol=m3u8_native]/best[ext=mp4][height<=480]/best[height<=480]"),
        ("360p",  "360p",            "best[ext=mp4][height<=360]/worst"),
    ]

    nonisolated static func checkInstalled() -> Bool { executablePath != nil }

    nonisolated static var effectivePath: String? { executablePath }

    nonisolated private static var executablePath: String? {
        let custom = AppSettings.shared.ytDlpCustomPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty, FileManager.default.fileExists(atPath: custom) { return custom }
        if let path = defaultPaths.first(where: { FileManager.default.fileExists(atPath: $0) }) { return path }
        return which("yt-dlp")
    }

    nonisolated private static func which(_ name: String) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [name]
        process.standardOutput = pipe
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return path
        } catch { return nil }
    }

    static let fallbackFormats = ["best[ext=mp4]", "best", "worst"]

    nonisolated static func streamURL(for videoId: String) async throws -> URL {
        guard let exec = executablePath else { throw YtDlpError.notInstalled }
        let qualityId = AppSettings.shared.preferredQuality
        let preferred = qualityFormats.first { $0.id == qualityId }?.format
        let formats = preferred.map { [$0] + fallbackFormats } ?? fallbackFormats
        var lastError: Error = YtDlpError.extractionFailed()
        for format in formats {
            do {
                return try await run(exec: exec, format: format, videoId: videoId)
            } catch { lastError = error }
        }
        throw lastError
    }

    nonisolated private static func run(exec: String, format: String, videoId: String) async throws -> URL {
        let process = Process()
        let pipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: exec)
        process.arguments = ["-g", "--no-playlist", "--format", format,
                             "https://www.youtube.com/watch?v=\(videoId)"]
        process.standardOutput = pipe
        process.standardError = errPipe
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { _ in
                    let raw = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    let urlString = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        .components(separatedBy: "\n").first ?? ""
                    if !urlString.isEmpty, let url = URL(string: urlString) {
                        continuation.resume(returning: url)
                    } else {
                        let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                        continuation.resume(throwing: YtDlpError.extractionFailed(stderr))
                    }
                }
                do { try process.run() }
                catch { continuation.resume(throwing: error) }
            }
        } onCancel: {
            process.terminate()
        }
    }

    enum YtDlpError: LocalizedError {
        case notInstalled, extractionFailed(String = "")
        var errorDescription: String? {
            switch self {
            case .notInstalled: return "yt-dlp not found. Run: brew install yt-dlp"
            case .extractionFailed(let stderr):
                return stderr.isEmpty ? "Could not extract video stream URL" : stderr
            }
        }
    }
}
