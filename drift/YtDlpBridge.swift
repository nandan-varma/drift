import Foundation
import OSLog

private let log = Logger(subsystem: "com.nandanvarma.drift", category: "YtDlpBridge")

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
        guard let exec = executablePath else {
            log.warning("streamURL: yt-dlp not installed")
            throw YtDlpError.notInstalled
        }
        let qualityId = AppSettings.shared.preferredQuality
        let preferred = qualityFormats.first { $0.id == qualityId }?.format
        let formats = preferred.map { [$0] + fallbackFormats } ?? fallbackFormats
        log.debug("streamURL id=\(videoId) quality=\(qualityId) formats=\(formats.count)")
        var lastError: Error = YtDlpError.extractionFailed()
        for format in formats {
            do {
                let url = try await run(exec: exec, format: format, videoId: videoId)
                log.debug("streamURL id=\(videoId) format=\(format) OK")
                return url
            } catch { lastError = error }
        }
        log.warning("streamURL id=\(videoId) all formats failed")
        throw lastError
    }

    nonisolated static func streamURL(for videoId: String, formatId: String) async throws -> URL {
        guard let exec = executablePath else { throw YtDlpError.notInstalled }
        let preferred = qualityFormats.first { $0.id == formatId }?.format
        let formats = preferred.map { [$0] + fallbackFormats } ?? fallbackFormats
        var lastError: Error = YtDlpError.extractionFailed()
        for format in formats {
            do {
                return try await run(exec: exec, format: format, videoId: videoId)
            } catch { lastError = error }
        }
        throw lastError
    }

    nonisolated static func chapters(for videoId: String) async throws -> [Chapter] {
        let start = Date()
        do {
            let data = try await runYtDlp(arguments: [
                "--dump-json", "--no-playlist",
                "--skip-download", "--no-warnings",
                "https://www.youtube.com/watch?v=\(videoId)"
            ])
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let chaptersData = json["chapters"] as? [[String: Any]],
                  let chaptersJSON = try? JSONSerialization.data(withJSONObject: chaptersData) else {
                throw YtDlpError.extractionFailed("No chapters found")
            }
            let chapters = try JSONDecoder().decode([Chapter].self, from: chaptersJSON)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("chapters id=\(videoId) count=\(chapters.count) (\(ms)ms)")
            return chapters
        } catch {
            log.warning("chapters id=\(videoId) failed: \(error.localizedDescription)")
            throw error
        }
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

    nonisolated static func comments(for videoId: String) async throws -> CommentsResponse {
        let start = Date()
        do {
            let data = try await runYtDlp(arguments: [
                "--dump-json", "--no-playlist", "--skip-download", "--no-warnings", "--get-comments",
                "https://www.youtube.com/watch?v=\(videoId)"
            ], timeout: 30)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let raw = json["comments"] as? [[String: Any]] else {
                throw YtDlpError.extractionFailed("No comments in output")
            }
            let topLevel = raw.filter { ($0["parent"] as? String) == "root" }.map { Comment(ytDlp: $0) }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("comments id=\(videoId) count=\(topLevel.count) (\(ms)ms)")
            return CommentsResponse(comments: topLevel)
        } catch {
            log.warning("comments id=\(videoId) failed: \(error.localizedDescription)")
            throw error
        }
    }

    nonisolated static func videoDetail(for videoId: String) async throws -> VideoDetail {
        let start = Date()
        do {
            let data = try await runYtDlp(arguments: [
                "--dump-json", "--no-playlist",
                "--skip-download", "--no-warnings",
                "https://www.youtube.com/watch?v=\(videoId)"
            ])
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw YtDlpError.extractionFailed("Invalid JSON output")
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("videoDetail id=\(videoId) OK (\(ms)ms)")
            return VideoDetail(from: json, videoId: videoId)
        } catch {
            log.warning("videoDetail id=\(videoId) failed: \(error.localizedDescription)")
            throw error
        }
    }

    nonisolated private static func runYtDlp(
        arguments: [String],
        timeout: TimeInterval = 15
    ) async throws -> Data {
        guard let exec = executablePath else {
            log.warning("yt-dlp not installed")
            throw YtDlpError.notInstalled
        }
        let args = arguments.joined(separator: " ")
        log.debug("run args=\(args)")
        let process = Process()
        let pipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: exec)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = errPipe

        return try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        process.terminationHandler = { _ in
                            let data = pipe.fileHandleForReading.readDataToEndOfFile()
                            let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                            if data.isEmpty, !stderr.isEmpty {
                                log.warning("yt-dlp stderr: \(stderr)")
                                continuation.resume(throwing: YtDlpError.extractionFailed(stderr))
                            } else {
                                continuation.resume(returning: data)
                            }
                        }
                        do { try process.run() }
                        catch { continuation.resume(throwing: error) }
                    }
                } onCancel: {
                    log.debug("yt-dlp cancelled, terminating")
                    process.terminate()
                }
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                log.warning("yt-dlp timed out after \(timeout)s")
                process.terminate()
                throw YtDlpError.timeout
            }
            let result = try await group.next()!
            group.cancelAll()
            let size = ByteCountFormatter.string(fromByteCount: Int64(result.count), countStyle: .file)
            log.debug("yt-dlp done size=\(size)")
            return result
        }
    }

    nonisolated private static func runYtDlpUntimed(arguments: [String]) async throws -> Data {
        guard let exec = executablePath else {
            log.warning("yt-dlp not installed")
            throw YtDlpError.notInstalled
        }
        let args = arguments.joined(separator: " ")
        log.debug("runUntimed args=\(args)")
        let process = Process()
        let pipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: exec)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = errPipe

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { _ in
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    if data.isEmpty, !stderr.isEmpty {
                        log.warning("yt-dlp stderr: \(stderr)")
                        continuation.resume(throwing: YtDlpError.extractionFailed(stderr))
                    } else {
                        continuation.resume(returning: data)
                    }
                }
                do { try process.run() }
                catch { continuation.resume(throwing: error) }
            }
        } onCancel: {
            log.debug("yt-dlp untimed cancelled, terminating")
            process.terminate()
        }
    }

    enum YtDlpError: LocalizedError {
        case notInstalled, extractionFailed(String = ""), timeout
        var errorDescription: String? {
            switch self {
            case .notInstalled: return "yt-dlp not found. Run: brew install yt-dlp"
            case .extractionFailed(let stderr):
                return stderr.isEmpty ? "Could not extract video stream URL" : stderr
            case .timeout: return "yt-dlp timed out"
            }
        }
    }
}
