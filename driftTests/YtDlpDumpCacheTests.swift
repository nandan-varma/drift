import Foundation
import Testing

@testable import drift

private actor FetchCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

struct YtDlpDumpCacheTests {

    @Test func cachesRecentResult() async throws {
        let counter = FetchCounter()
        let cache = YtDlpDumpCache { id in
            await counter.increment()
            return Data(id.utf8)
        }
        let first = try await cache.dump(for: "video1")
        let second = try await cache.dump(for: "video1")
        #expect(first == Data("video1".utf8))
        #expect(second == first)
        #expect(await counter.count == 1)
    }

    @Test func distinctVideosFetchedIndependently() async throws {
        let counter = FetchCounter()
        let cache = YtDlpDumpCache { id in
            await counter.increment()
            return Data(id.utf8)
        }
        _ = try await cache.dump(for: "video1")
        _ = try await cache.dump(for: "video2")
        #expect(await counter.count == 2)
    }

    @Test func concurrentCallsShareSingleFlight() async throws {
        let counter = FetchCounter()
        let cache = YtDlpDumpCache { id in
            await counter.increment()
            try? await Task.sleep(for: .milliseconds(50))
            return Data(id.utf8)
        }
        async let first = cache.dump(for: "video1")
        async let second = cache.dump(for: "video1")
        let results = try await [first, second]
        #expect(results[0] == results[1])
        #expect(await counter.count == 1)
    }

    @Test func retriesTwiceThenThrows() async {
        let counter = FetchCounter()
        let cache = YtDlpDumpCache { _ in
            await counter.increment()
            throw YtDlpBridge.YtDlpError.extractionFailed()
        }
        await #expect(throws: YtDlpBridge.YtDlpError.self) {
            _ = try await cache.dump(for: "video1")
        }
        #expect(await counter.count == 2)
    }
}
