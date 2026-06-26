import Foundation

enum InvidiousAPI {
    static let defaultInstances = [
        "https://inv.zoomerville.com",
        "https://inv.nadeko.net",
        "https://invidious.privacydev.net",
        "https://invidious.lunar.icu",
        "https://yt.cdaut.de"
    ]

    private static var effectiveInstances: [String] {
        let s = AppSettings.shared
        let custom = s.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !custom.isEmpty else { return defaultInstances }
        return s.useOnlyPrimary ? [custom] : [custom] + defaultInstances.filter { $0 != custom }
    }

    private static func fetch<T: Decodable>(path: String) async throws -> T {
        let timeout = AppSettings.shared.requestTimeout
        var lastError: Error = URLError(.cannotConnectToHost)
        for instance in effectiveInstances {
            guard let url = URL(string: instance + path) else { continue }
            var req = URLRequest(url: url, timeoutInterval: timeout)
            req.timeoutInterval = timeout
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    static func trending() async throws -> [Video] {
        let region = AppSettings.shared.trendingRegion
        return try await fetch(path: "/api/v1/trending?region=\(region)")
    }

    static func search(query: String, page: Int = 1) async throws -> [Video] {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        return try await fetch(path: "/api/v1/search?q=\(q)&type=video&page=\(page)")
    }

    static func video(id: String) async throws -> Video {
        try await fetch(path: "/api/v1/videos/\(id)")
    }

    static func comments(videoId: String, sortBy: String = "top") async throws -> CommentsResponse {
        try await fetch(path: "/api/v1/comments/\(videoId)?sort_by=\(sortBy)")
    }

    static func moreComments(videoId: String, continuation: String) async throws -> CommentsResponse {
        let enc = continuation.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? continuation
        return try await fetch(path: "/api/v1/comments/\(videoId)?continuation=\(enc)")
    }

    static func channel(id: String) async throws -> Channel {
        try await fetch(path: "/api/v1/channels/\(id)")
    }

    static func channelVideos(id: String, page: Int = 1) async throws -> [Video] {
        struct Page: Decodable { let videos: [Video] }
        let p: Page = try await fetch(path: "/api/v1/channels/\(id)/videos?page=\(page)")
        return p.videos
    }

    // For settings connection test: returns instance URL + latency ms on success
    static func testInstance(_ instance: String) async -> Result<(String, Int), Error> {
        let url = URL(string: instance + "/api/v1/trending?region=US")!
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.timeoutInterval = 10
        let start = Date()
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return .failure(URLError(.badServerResponse))
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            return .success((instance, ms))
        } catch {
            return .failure(error)
        }
    }
}
