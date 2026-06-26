import Foundation

// MARK: - Typed errors

enum APIError: LocalizedError {
    case noInstances
    case decodingFailed
    case badStatus(Int)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noInstances:        return "No Invidious instances configured"
        case .decodingFailed:     return "Could not parse server response"
        case .badStatus(let c):   return "Server returned HTTP \(c)"
        case .cancelled:          return "Request cancelled"
        }
    }
}

// MARK: - API client

enum InvidiousAPI {
    static let defaultInstances = [
        "https://yewtu.be",
        "https://inv.nadeko.net",
        "https://invidious.io",
        "https://vid.puffyan.us",
        "https://invidious.lunar.icu",
        "https://yt.cdaut.de",
        "https://invidious.privacydev.net",
        "https://inv.zoomerville.com"
    ]

    private static var effectiveInstances: [String] {
        let s = AppSettings.shared
        let custom = s.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !custom.isEmpty else { return defaultInstances }
        return s.useOnlyPrimary ? [custom] : [custom] + defaultInstances.filter { $0 != custom }
    }

    // MARK: - Cache

    private actor Cache {
        var store: [String: (data: Data, expiry: Date)] = [:]

        func get(_ key: String) -> Data? {
            guard let e = store[key], e.expiry > Date() else { return nil }
            return e.data
        }

        func set(_ key: String, data: Data, ttl: TimeInterval) {
            // Evict expired, then oldest if still over limit
            if store.count >= 200 {
                let now = Date()
                store = store.filter { $0.value.expiry > now }
                if store.count >= 200,
                   let oldest = store.min(by: { $0.value.expiry < $1.value.expiry }) {
                    store.removeValue(forKey: oldest.key)
                }
            }
            store[key] = (data, Date().addingTimeInterval(ttl))
        }

        func clear() { store.removeAll() }
    }

    private static let cache = Cache()
    static func clearCache() async { await cache.clear() }

    // MARK: - Core fetch — races all instances in parallel, returns first valid response

    private static func fetch<T: Decodable>(_ type: T.Type = T.self,
                                            path: String,
                                            ttl: TimeInterval = 300) async throws -> T {
        // Cache hit
        if let data = await cache.get(path),
           let decoded = try? JSONDecoder().decode(T.self, from: data) { return decoded }

        let instances = effectiveInstances
        guard !instances.isEmpty else { throw APIError.noInstances }

        let timeout = AppSettings.shared.requestTimeout

        return try await withThrowingTaskGroup(of: Data.self) { group in
            for instance in instances {
                guard let url = URL(string: instance + path) else { continue }
                group.addTask {
                    var req = URLRequest(url: url, timeoutInterval: timeout)
                    req.cachePolicy = .reloadIgnoringLocalCacheData  // our Cache actor owns TTL
                    let (data, response) = try await URLSession.shared.data(for: req)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw APIError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
                    }
                    return data
                }
            }

            var lastError: Error = APIError.noInstances
            while let result = await group.nextResult() {
                switch result {
                case .success(let data):
                    if let decoded = try? JSONDecoder().decode(T.self, from: data) {
                        group.cancelAll()
                        await cache.set(path, data: data, ttl: ttl)
                        return decoded
                    }
                    lastError = APIError.decodingFailed
                case .failure(let error):
                    if (error as? CancellationError) != nil { continue }
                    lastError = error
                }
            }
            throw lastError
        }
    }

    // MARK: - Endpoints

    static func trending(type: String = "default") async throws -> [Video] {
        let region = AppSettings.shared.trendingRegion
        let typeParam = type == "default" ? "" : "&type=\(type)"
        return try await fetch(path: "/api/v1/trending?region=\(region)\(typeParam)", ttl: 600)
    }

    static func popular() async throws -> [Video] {
        try await fetch(path: "/api/v1/popular", ttl: 600)
    }

    static func search(query: String, page: Int = 1, sort: String = "relevance",
                       duration: String = "", date: String = "") async throws -> [Video] {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let region = AppSettings.shared.trendingRegion
        var path = "/api/v1/search?q=\(q)&type=video&page=\(page)&region=\(region)"
        if sort != "relevance" { path += "&sort_by=\(sort)" }
        if !duration.isEmpty  { path += "&duration=\(duration)" }
        if !date.isEmpty      { path += "&date=\(date)" }
        return try await fetch(path: path, ttl: 300)
    }

    static func video(id: String) async throws -> Video {
        try await fetch(path: "/api/v1/videos/\(id)", ttl: 1800)
    }

    static func comments(videoId: String, sortBy: String = "top") async throws -> CommentsResponse {
        try await fetch(path: "/api/v1/comments/\(videoId)?sort_by=\(sortBy)", ttl: 300)
    }

    static func moreComments(videoId: String, continuation: String) async throws -> CommentsResponse {
        let enc = continuation.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? continuation
        return try await fetch(path: "/api/v1/comments/\(videoId)?continuation=\(enc)", ttl: 60)
    }

    static func channel(id: String) async throws -> Channel {
        try await fetch(path: "/api/v1/channels/\(id)", ttl: 1800)
    }

    static func channelVideos(id: String, page: Int = 1) async throws -> [Video] {
        struct Page: Decodable { let videos: [Video] }
        let p: Page = try await fetch(path: "/api/v1/channels/\(id)/videos?page=\(page)", ttl: 600)
        return p.videos
    }

    static func searchSuggestions(query: String) async throws -> [String] {
        struct Resp: Decodable { let suggestions: [String] }
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let r: Resp = try await fetch(path: "/api/v1/search/suggestions?q=\(q)", ttl: 60)
        return r.suggestions
    }

    // Bypasses cache — used by Settings connection test
    static func testInstance(_ instance: String) async -> Result<(String, Int), Error> {
        let url = URL(string: instance + "/api/v1/trending?region=US")!
        let req = URLRequest(url: url, timeoutInterval: 10)
        let start = Date()
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return .failure(URLError(.badServerResponse))
            }
            return .success((instance, Int(Date().timeIntervalSince(start) * 1000)))
        } catch {
            return .failure(error)
        }
    }
}
