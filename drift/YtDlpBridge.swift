import Foundation

private final class PipeAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    func attach(to handle: FileHandle) {
        handle.readabilityHandler = { [weak self] fh in
            let chunk = fh.availableData
            guard let self, !chunk.isEmpty else { return }
            self.lock.lock()
            self.storage.append(chunk)
            self.lock.unlock()
        }
    }

    func finish(draining handle: FileHandle) -> Data {
        handle.readabilityHandler = nil
        let remainder = handle.readDataToEndOfFile()
        lock.lock()
        if !remainder.isEmpty { storage.append(remainder) }
        let result = storage
        lock.unlock()
        return result
    }
}

enum YtDlpBridge {
    private static let log = DriftLog.ytdlp
    private static let defaultPaths = ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"]

    static let qualityFormats: [(id: String, label: String, format: String)] = [
        ("best", "Best available", "best[protocol=m3u8_native]/best[ext=mp4]/best"),
        ("1080p", "1080p", "best[protocol=m3u8_native]/best[ext=mp4][height<=1080]/best[height<=1080]"),
        ("720p", "720p", "best[protocol=m3u8_native]/best[ext=mp4][height<=720]/best[height<=720]"),
        ("480p", "480p", "best[protocol=m3u8_native]/best[ext=mp4][height<=480]/best[height<=480]"),
        ("360p", "360p", "best[ext=mp4][height<=360]/worst"),
    ]

    nonisolated static func checkInstalled() -> Bool { executablePath != nil }

    nonisolated static func checkInstalledAsync() async -> Bool {
        await Task.detached { checkInstalled() }.value
    }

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
        let accumulator = PipeAccumulator()
        accumulator.attach(to: pipe.fileHandleForReading)
        do {
            try process.run()
            process.waitUntilExit()
            let data = accumulator.finish(draining: pipe.fileHandleForReading)
            let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return path
        } catch { return nil }
    }

    static let fallbackFormats = ["best[ext=mp4]", "best", "worst"]

    nonisolated private static func runProcess(
        executable: String, arguments: [String], timeout: TimeInterval?
    ) async throws -> (stdout: Data, stderr: Data) {
        let process = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = outPipe
        process.standardError = errPipe

        let outAccumulator = PipeAccumulator()
        let errAccumulator = PipeAccumulator()
        outAccumulator.attach(to: outPipe.fileHandleForReading)
        errAccumulator.attach(to: errPipe.fileHandleForReading)
        try process.run()

        return try await withThrowingTaskGroup(of: (stdout: Data, stderr: Data).self) { group in
            group.addTask {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        process.terminationHandler = { _ in
                            let stdout = outAccumulator.finish(draining: outPipe.fileHandleForReading)
                            let stderr = errAccumulator.finish(draining: errPipe.fileHandleForReading)
                            continuation.resume(returning: (stdout, stderr))
                        }
                    }
                } onCancel: {
                    process.terminate()
                }
            }
            if let timeout {
                group.addTask {
                    try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    process.terminate()
                    throw YtDlpError.timeout
                }
            }
            guard let result = try await group.next() else { throw YtDlpError.timeout }
            group.cancelAll()
            return result
        }
    }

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

    nonisolated static func downloadVideo(
        videoId: String, formatId: String, destinationDirectory: URL
    ) async throws -> URL {
        guard let exec = executablePath else {
            log.warning("downloadVideo: yt-dlp not installed")
            throw YtDlpError.notInstalled
        }
        let format = qualityFormats.first { $0.id == formatId }?.format ?? fallbackFormats[0]
        log.debug("downloadVideo id=\(videoId) format=\(format) dest=\(destinationDirectory.path)")
        let (stdout, stderr) = try await runProcess(
            executable: exec,
            arguments: [
                "--no-warnings", "--newline",
                "-f", format,
                "-o", "%(title).150s [%(id)s].%(ext)s",
                "--paths", destinationDirectory.path,
                "--print", "after_move:filepath",
                "--no-playlist",
                "https://www.youtube.com/watch?v=\(videoId)"
            ],
            timeout: nil
        )
        let out = String(data: stdout, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let path = out.components(separatedBy: "\n").last ?? out
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
            let stderrStr = String(data: stderr, encoding: .utf8) ?? ""
            log.warning("downloadVideo id=\(videoId) failed: \(stderrStr)")
            throw YtDlpError.extractionFailed(stderrStr)
        }
        log.debug("downloadVideo id=\(videoId) OK path=\(path)")
        return URL(fileURLWithPath: path)
    }

    nonisolated static func chapters(for videoId: String) async throws -> [Chapter] {
        let start = Date()
        do {
            let data = try await YtDlpDumpCache.shared.dump(for: videoId)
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
        let (stdout, stderr) = try await runProcess(
            executable: exec,
            arguments: ["-g", "--no-playlist", "--format", format, "https://www.youtube.com/watch?v=\(videoId)"],
            timeout: 20
        )
        let raw = String(data: stdout, encoding: .utf8) ?? ""
        let urlString = raw.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? ""
        guard !urlString.isEmpty, let url = URL(string: urlString) else {
            throw YtDlpError.extractionFailed(String(data: stderr, encoding: .utf8) ?? "")
        }
        return url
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
            let data = try await YtDlpDumpCache.shared.dump(for: videoId)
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

    nonisolated static func channelDetail(for channelId: String) async throws -> ChannelDetail {
        let start = Date()
        do {
            let data = try await runYtDlp(arguments: [
                "--dump-single-json", "--flat-playlist", "--playlist-items", "1-30",
                "--no-warnings", "--skip-download",
                "https://www.youtube.com/channel/\(channelId)/videos"
            ], timeout: 20)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw YtDlpError.extractionFailed("Invalid JSON output")
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("channelDetail id=\(channelId) OK (\(ms)ms)")
            return ChannelDetail(fromYtDlp: json, channelId: channelId)
        } catch {
            log.warning("channelDetail id=\(channelId) failed: \(error.localizedDescription)")
            throw error
        }
    }

    nonisolated fileprivate static func runYtDlp(
        arguments: [String],
        timeout: TimeInterval = 15
    ) async throws -> Data {
        guard let exec = executablePath else {
            log.warning("yt-dlp not installed")
            throw YtDlpError.notInstalled
        }
        log.debug("run args=\(arguments.joined(separator: " "))")
        let (stdout, stderr) = try await runProcess(executable: exec, arguments: arguments, timeout: timeout)
        if stdout.isEmpty, !stderr.isEmpty {
            let stderrStr = String(data: stderr, encoding: .utf8) ?? ""
            log.warning("yt-dlp stderr: \(stderrStr)")
            throw YtDlpError.extractionFailed(stderrStr)
        }
        let size = ByteCountFormatter.string(fromByteCount: Int64(stdout.count), countStyle: .file)
        log.debug("yt-dlp done size=\(size)")
        return stdout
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

actor YtDlpDumpCache {
    static let shared = YtDlpDumpCache()

    private var inFlight: [String: Task<Data, Error>] = [:]
    private var recent: [String: (data: Data, date: Date)] = [:]
    private static let recentTTL: TimeInterval = 300
    private let fetch: (String) async throws -> Data

    init(fetch: @escaping (String) async throws -> Data = YtDlpDumpCache.fetchViaYtDlp) {
        self.fetch = fetch
    }

    private static func fetchViaYtDlp(videoId: String) async throws -> Data {
        try await YtDlpBridge.runYtDlp(arguments: [
            "--dump-json", "--no-playlist",
            "--skip-download", "--no-warnings",
            "https://www.youtube.com/watch?v=\(videoId)"
        ], timeout: 30)
    }

    func dump(for videoId: String) async throws -> Data {
        if let hit = recent[videoId], Date().timeIntervalSince(hit.date) < Self.recentTTL {
            return hit.data
        }
        if let existing = inFlight[videoId] {
            return try await existing.value
        }
        let task = Task<Data, Error> {
            var lastError: Error = YtDlpBridge.YtDlpError.extractionFailed()
            for attempt in 1...2 {
                do {
                    return try await fetch(videoId)
                } catch {
                    lastError = error
                    DriftLog.ytdlp.warning("dump attempt \(attempt)/2 failed id=\(videoId): \(error.localizedDescription)")
                }
            }
            throw lastError
        }
        inFlight[videoId] = task
        defer {
            inFlight[videoId] = nil
            pruneRecent()
        }
        let data = try await task.value
        recent[videoId] = (data, Date())
        return data
    }

    private func pruneRecent() {
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0.value.date) < Self.recentTTL }
    }
}
