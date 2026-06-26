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
        return defaultPaths.first { FileManager.default.fileExists(atPath: $0) }
    }

    // ponytail: process not killed on task cancel — add withTaskCancellationHandler if needed
    nonisolated static func streamURL(for videoId: String) async throws -> URL {
        guard let exec = executablePath else { throw YtDlpError.notInstalled }
        let qualityId = AppSettings.shared.preferredQuality
        let format = qualityFormats.first { $0.id == qualityId }?.format ?? qualityFormats[0].format
        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let pipe = Pipe()
            let errPipe = Pipe()
            process.executableURL = URL(fileURLWithPath: exec)
            process.arguments = ["-g", "--no-playlist", "--format", format, "https://www.youtube.com/watch?v=\(videoId)"]
            process.standardOutput = pipe
            process.standardError = errPipe
            process.terminationHandler = { _ in
                let raw = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let urlString = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    .components(separatedBy: "\n").first ?? ""
                if !urlString.isEmpty, let url = URL(string: urlString) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: YtDlpError.extractionFailed)
                }
            }
            do { try process.run() }
            catch { continuation.resume(throwing: error) }
        }
    }

    enum YtDlpError: LocalizedError {
        case notInstalled, extractionFailed
        var errorDescription: String? {
            switch self {
            case .notInstalled: return "yt-dlp not found. Run: brew install yt-dlp"
            case .extractionFailed: return "Could not extract video stream URL"
            }
        }
    }
}
