import Foundation
import Testing

@testable import drift

struct InvidiousAPIClientTests {

    @Test func looksLikeJSONAcceptsObject() {
        let data = Data(#"{"key":"value"}"#.utf8)
        #expect(InvidiousAPIClient.looksLikeJSON(data))
    }

    @Test func looksLikeJSONAcceptsArray() {
        let data = Data("[1,2,3]".utf8)
        #expect(InvidiousAPIClient.looksLikeJSON(data))
    }

    @Test func looksLikeJSONSkipsLeadingWhitespace() {
        let data = Data("  \n\t {\"key\":1}".utf8)
        #expect(InvidiousAPIClient.looksLikeJSON(data))
    }

    @Test func looksLikeJSONRejectsHTML() {
        let data = Data("<html><body>Just a moment...</body></html>".utf8)
        #expect(!InvidiousAPIClient.looksLikeJSON(data))
    }

    @Test func looksLikeJSONRejectsEmptyData() {
        #expect(!InvidiousAPIClient.looksLikeJSON(Data()))
    }

    @Test func looksLikeJSONRejectsWhitespaceOnly() {
        #expect(!InvidiousAPIClient.looksLikeJSON(Data("   \n\t".utf8)))
    }

    @Test func isCancellationDetectsCancellationError() {
        #expect(InvidiousAPIClient.isCancellation(CancellationError()))
    }

    @Test func isCancellationDetectsCancelledURLError() {
        #expect(InvidiousAPIClient.isCancellation(URLError(.cancelled)))
    }

    @Test func isCancellationRejectsOtherURLErrors() {
        #expect(!InvidiousAPIClient.isCancellation(URLError(.timedOut)))
    }

    @Test func isCancellationRejectsUnrelatedErrors() {
        #expect(!InvidiousAPIClient.isCancellation(APIError.noInstances))
    }

    @Test func cacheKeyIsBarePathWhenNoQueryItems() {
        let key = InvidiousAPIClient.shared.cacheKey(for: .stats)
        #expect(key == "/api/v1/stats")
    }

    @Test func cacheKeyIncludesQueryItems() {
        let key = InvidiousAPIClient.shared.cacheKey(for: .trending(region: "US", type: "music"))
        #expect(key == "/api/v1/trending?region=US&type=music")
    }

    @Test func cacheKeySortsQueryItemsAlphabetically() {
        let key = InvidiousAPIClient.shared.cacheKey(for: .channelSearch(id: "UC123", query: "swift", page: 1))
        #expect(key == "/api/v1/channels/UC123/search?page=1&q=swift")
    }
}
