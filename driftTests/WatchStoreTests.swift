import Foundation
import Testing

@testable import drift

struct WatchStoreTests {

    @Test func recordVideoAddsToHistory() {
        let store = WatchStore()
        let video = VideoObject(
            videoId: "test1",
            title: "Test Video",
            author: "Test Author",
            authorId: "UCtest",
            videoThumbnails: [],
            lengthSeconds: 100
        )
        store.record(video: video)
        #expect(store.isWatched("test1"))
    }

    @Test func recordVideoMovesToFront() {
        let store = WatchStore()
        let video1 = VideoObject(videoId: "v1", title: "First", author: "A1", authorId: "UC1", videoThumbnails: [], lengthSeconds: 10)
        let video2 = VideoObject(videoId: "v2", title: "Second", author: "A2", authorId: "UC2", videoThumbnails: [], lengthSeconds: 20)

        store.record(video: video1)
        store.record(video: video2)

        #expect(store.history.first?.videoId == "v2")
    }

    @Test func isWatchedReturnsFalseForUnknown() {
        let store = WatchStore()
        #expect(!store.isWatched("unknown"))
    }

    @Test func removeFromHistory() {
        let store = WatchStore()
        let video = VideoObject(videoId: "remove-me", title: "Remove", author: "A", authorId: "UC", videoThumbnails: [], lengthSeconds: 10)
        store.record(video: video)
        store.removeFromHistory("remove-me")
        #expect(!store.isWatched("remove-me"))
    }

    @Test func clearHistory() {
        let store = WatchStore()
        let video = VideoObject(videoId: "clear-me", title: "Clear", author: "A", authorId: "UC", videoThumbnails: [], lengthSeconds: 10)
        store.record(video: video)
        store.clearHistory()
        #expect(store.history.isEmpty)
    }

    @Test func watchLaterAddAndRemove() {
        let store = WatchStore()
        let video = VideoObject(videoId: "wl", title: "Watch Later", author: "A", authorId: "UC", videoThumbnails: [], lengthSeconds: 10)

        store.addToWatchLater(video)
        #expect(store.isInWatchLater("wl"))

        store.removeFromWatchLater("wl")
        #expect(!store.isInWatchLater("wl"))
    }

    @Test func progressTracking() {
        let store = WatchStore()
        let video = VideoObject(videoId: "prog", title: "Progress", author: "A", authorId: "UC", videoThumbnails: [], lengthSeconds: 100)

        store.record(video: video)
        store.updateProgress(videoId: "prog", seconds: 50)

        #expect(store.progress(for: "prog") == 50)
    }

    @Test func progressFraction() {
        let entry = WatchEntry(videoId: "frac", title: "Fraction", author: "A", authorId: "UC",
                               thumbnailURLString: "", durationSeconds: 100,
                               progressSeconds: 25, watchedAt: Date())
        #expect(entry.progressFraction == 0.25)
    }
}
