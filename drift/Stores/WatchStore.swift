import Foundation

struct WatchEntry: Codable, Identifiable {
    let videoId: String
    let title: String
    let author: String
    let authorId: String
    let thumbnailURLString: String
    let durationSeconds: Int
    var progressSeconds: Double
    var watchedAt: Date
    var id: String { videoId }

    var asVideo: VideoObject {
        let thumbs: [Thumbnail] = thumbnailURLString.isEmpty ? [] :
            [Thumbnail(quality: "maxresdefault", url: thumbnailURLString, width: 1280, height: 720)]
        return VideoObject(videoId: videoId, title: title, author: author, authorId: authorId,
                           videoThumbnails: thumbs, lengthSeconds: durationSeconds)
    }

    var progressFraction: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(progressSeconds / Double(durationSeconds), 1)
    }
}

@Observable final class WatchStore {
    static let shared = WatchStore()

    var history: [WatchEntry] = []
    var watchLater: [WatchEntry] = []
    private var historySaveWork: DispatchWorkItem?

    private let historyKey = "drift.history"
    private let watchLaterKey = "drift.watchLater"

    init() { load() }

    func record(video: VideoObject) {
        let thumbURL = video.hqThumbnailURL?.absoluteString ?? ""
        let existing = history.first(where: { $0.videoId == video.videoId })
        let entry = WatchEntry(
            videoId: video.videoId, title: video.title, author: video.author, authorId: video.authorId,
            thumbnailURLString: thumbURL, durationSeconds: video.lengthSeconds,
            progressSeconds: existing?.progressSeconds ?? 0, watchedAt: Date()
        )
        history.removeAll { $0.videoId == video.videoId }
        history.insert(entry, at: 0)
        let max = AppSettings.shared.maxHistoryCount
        if history.count > max { history = Array(history.prefix(max)) }
        saveHistory()
    }

    func trackIfNeeded(videoId: String) {
        guard !isWatched(videoId) else { return }
        let entry = WatchEntry(
            videoId: videoId, title: "", author: "", authorId: "",
            thumbnailURLString: "https://i.ytimg.com/vi/\(videoId)/maxresdefault.jpg",
            durationSeconds: 0, progressSeconds: 0, watchedAt: Date()
        )
        history.insert(entry, at: 0)
        let max = AppSettings.shared.maxHistoryCount
        if history.count > max { history = Array(history.prefix(max)) }
        saveHistory()
    }

    func updateProgress(videoId: String, seconds: Double) {
        guard seconds > 0 else { return }
        trackIfNeeded(videoId: videoId)
        if let i = history.firstIndex(where: { $0.videoId == videoId }) {
            history[i].progressSeconds = seconds
            history[i].watchedAt = Date()
            scheduleHistorySave()
        }
    }

    private func scheduleHistorySave() {
        historySaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveHistory() }
        historySaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    func progress(for videoId: String) -> Double? {
        history.first(where: { $0.videoId == videoId }).map { $0.progressSeconds }
    }

    func isWatched(_ videoId: String) -> Bool {
        history.contains { $0.videoId == videoId }
    }

    func removeFromHistory(_ videoId: String) {
        history.removeAll { $0.videoId == videoId }
        saveHistory()
    }

    func clearHistory() {
        history = []
        saveHistory()
    }

    // MARK: - Watch Later

    func addToWatchLater(_ video: VideoObject) {
        guard !isInWatchLater(video.videoId) else { return }
        let thumbURL = video.hqThumbnailURL?.absoluteString ?? ""
        let entry = WatchEntry(
            videoId: video.videoId, title: video.title, author: video.author, authorId: video.authorId,
            thumbnailURLString: thumbURL, durationSeconds: video.lengthSeconds,
            progressSeconds: 0, watchedAt: Date()
        )
        watchLater.insert(entry, at: 0)
        saveWatchLater()
    }

    func removeFromWatchLater(_ videoId: String) {
        watchLater.removeAll { $0.videoId == videoId }
        saveWatchLater()
    }

    func isInWatchLater(_ videoId: String) -> Bool {
        watchLater.contains { $0.videoId == videoId }
    }

    func clearWatchLater() {
        watchLater = []
        saveWatchLater()
    }

    // MARK: - Persistence

    private func load() {
        if let d = UserDefaults.standard.data(forKey: historyKey),
           let v = try? JSONDecoder().decode([WatchEntry].self, from: d) { history = v }
        if let d = UserDefaults.standard.data(forKey: watchLaterKey),
           let v = try? JSONDecoder().decode([WatchEntry].self, from: d) { watchLater = v }
    }

    private func saveHistory() {
        if let d = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(d, forKey: historyKey)
        }
    }

    private func saveWatchLater() {
        if let d = try? JSONEncoder().encode(watchLater) {
            UserDefaults.standard.set(d, forKey: watchLaterKey)
        }
    }
}
