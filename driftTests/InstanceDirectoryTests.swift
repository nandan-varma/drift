import Foundation
import Testing

@testable import drift

struct InstanceDirectoryTests {

    private func jsonData(_ array: [[Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: array)
    }

    @Test func parseReturnsHttpsClearnetInstances() throws {
        let data = try jsonData([
            ["https://ok1.example.com", ["type": "https", "uri": "https://ok1.example.com"]],
            ["https://ok2.example.com", ["type": "https", "uri": "https://ok2.example.com"]],
            ["https://http-only.example.com", ["type": "http", "uri": "http://http-only.example.com"]]
        ])
        let result = InstanceDirectory.parse(data)
        #expect(result == ["https://ok1.example.com", "https://ok2.example.com"])
    }

    @Test func parseFiltersOverlayNetworkHosts() throws {
        let data = try jsonData([
            ["https://ok.example.com", ["type": "https", "uri": "https://ok.example.com"]],
            ["https://ygg.example", ["type": "https", "uri": "https://ygg.example"]],
            ["https://exit.onion", ["type": "https", "uri": "https://exit.onion"]],
            ["https://relay.example.i2p", ["type": "https", "uri": "https://relay.example.i2p"]],
            ["https://loki.example", ["type": "https", "uri": "https://loki.example"]]
        ])
        let result = InstanceDirectory.parse(data)
        #expect(result == ["https://ok.example.com"])
    }

    @Test func parseSkipsMalformedEntries() throws {
        let data = try jsonData([
            ["https://ok.example.com", ["type": "https", "uri": "https://ok.example.com"]],
            ["only-one-element"],
            ["https://not-a-dict.example.com", "not-a-dict"],
            ["https://empty.example.com", [:]],
            ["https://non-https.example.com", ["type": "https", "uri": "http://non-https.example.com"]],
            ["https://bad-url.example.com", ["type": "https", "uri": "not a url"]]
        ])
        let result = InstanceDirectory.parse(data)
        #expect(result == ["https://ok.example.com"])
    }

    @Test func parseEmptyData() {
        let data = Data("not json".utf8)
        #expect(InstanceDirectory.parse(data).isEmpty)
    }

    @Test func isClearnetReachableChecksHostComponents() {
        #expect(InstanceDirectory.isClearnetReachable(host: "invidious.example.com"))
        #expect(!InstanceDirectory.isClearnetReachable(host: "invidious.example.ygg"))
        #expect(!InstanceDirectory.isClearnetReachable(host: "onion.example.org"))
        #expect(!InstanceDirectory.isClearnetReachable(host: "my-i2p-relay.net"))
        #expect(!InstanceDirectory.isClearnetReachable(host: "loki-network.example"))
        #expect(InstanceDirectory.isClearnetReachable(host: "EXAMPLE.com"))
    }
}
