import Foundation

final class InvidiousAPIClient: InvidiousAPIProtocol {
    private let session: URLSession
    private let decoder: JSONDecoder
    private let cache = APICache()

    let defaultInstances = [
        "https://yewtu.be",
        "https://inv.nadeko.net",
        "https://invidious.io",
        "https://vid.puffyan.us",
        "https://invidious.lunar.icu",
        "https://yt.cdaut.de",
        "https://invidious.privacydev.net",
        "https://inv.zoomerville.com"
    ]

    init(session: URLSession = .shared, decoder: JSONDecoder = .init()) {
        self.session = session
        self.decoder = decoder
    }

    var instances: [String] {
        let s = AppSettings.shared
        let custom = s.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !custom.isEmpty else { return defaultInstances }
        return s.useOnlyPrimary ? [custom] : [custom] + defaultInstances.filter { $0 != custom }
    }

    var primaryInstance: String {
        instances.first ?? ""
    }

    // MARK: - Core fetch

    private func fetch<T: Decodable>(_ type: T.Type = T.self, endpoint: APIEndpoint) async throws -> T {
        let path = endpoint.path

        // Cache hit
        if endpoint.defaultTTL > 0,
           let data = await cache.get(cacheKey(for: endpoint)),
           let decoded = try? decoder.decode(T.self, from: data) {
            return decoded
        }

        let allInstances = instances
        guard !allInstances.isEmpty else { throw APIError.noInstances }

        let timeout = AppSettings.shared.requestTimeout
        let baseURLs = allInstances.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }

        return try await withThrowingTaskGroup(of: (Data, String).self) { group in
            for base in baseURLs {
                guard let url = buildURL(base: base, endpoint: endpoint) else { continue }
                group.addTask {
                    var req = URLRequest(url: url, timeoutInterval: timeout)
                    req.cachePolicy = .reloadIgnoringLocalCacheData
                    let (data, response) = try await self.session.data(for: req)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw APIError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
                    }
                    return (data, base)
                }
            }

            var lastError: Error = APIError.noInstances
            while let result = await group.nextResult() {
                switch result {
                case .success(let (data, _)):
                    if let decoded = try? self.decoder.decode(T.self, from: data) {
                        group.cancelAll()
                        if endpoint.defaultTTL > 0 {
                            await self.cache.set(self.cacheKey(for: endpoint), data: data, ttl: endpoint.defaultTTL)
                        }
                        return decoded
                    }
                    lastError = APIError.decodingFailed
                case .failure(let error):
                    if error is CancellationError { continue }
                    lastError = error
                }
            }
            throw lastError
        }
    }

    private func buildURL(base: String, endpoint: APIEndpoint) -> URL? {
        guard var components = URLComponents(string: base + endpoint.path) else { return nil }
        let items = endpoint.queryItems
        if !items.isEmpty {
            components.queryItems = items
        }
        return components.url
    }

    private func cacheKey(for endpoint: APIEndpoint) -> String {
        let base = endpoint.path
        let items = endpoint.queryItems
        if items.isEmpty { return base }
        let query = items.map { "\($0.name)=\($0.value ?? "")" }.sorted().joined(separator: "&")
        return "\(base)?\(query)"
    }

    private func fetchRaw(endpoint: APIEndpoint) async throws -> Data {
        let allInstances = instances
        guard !allInstances.isEmpty else { throw APIError.noInstances }
        let timeout = AppSettings.shared.requestTimeout
        let baseURLs = allInstances.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }

        return try await withThrowingTaskGroup(of: Data.self) { group in
            for base in baseURLs {
                guard let url = buildURL(base: base, endpoint: endpoint) else { continue }
                group.addTask {
                    var req = URLRequest(url: url, timeoutInterval: timeout)
                    req.cachePolicy = .reloadIgnoringLocalCacheData
                    let (data, response) = try await self.session.data(for: req)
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
                    group.cancelAll()
                    return data
                case .failure(let error):
                    if error is CancellationError { continue }
                    lastError = error
                }
            }
            throw lastError
        }
    }

    // MARK: - Stats

    func stats() async throws -> InstanceStats {
        try await fetch(endpoint: .stats)
    }

    // MARK: - Trending / Popular

    func trending(type: TrendingType = .default, region: String = "US") async throws -> [VideoObject] {
        try await fetch(endpoint: .trending(region: region, type: type.rawValue))
    }

    func popular() async throws -> [VideoObject] {
        try await fetch(endpoint: .popular)
    }

    // MARK: - Search

    func search(query: String, page: Int = 1, sort: SearchSort = .relevance,
                duration: DurationFilter? = nil, date: DateFilter? = nil,
                type: SearchType = .video, features: [FeatureFilter] = [],
                region: String = "US") async throws -> [SearchResult] {
        let featuresStr = features.map(\.rawValue).joined(separator: ",")
        return try await fetch(endpoint: .search(
            query: query,
            page: page,
            sort: sort.rawValue,
            duration: duration?.rawValue ?? "",
            date: date?.rawValue ?? "",
            type: type.rawValue,
            features: featuresStr,
            region: region
        ))
    }

    func searchSuggestions(query: String) async throws -> [String] {
        let resp: SearchSuggestionsResponse = try await fetch(endpoint: .searchSuggestions(query: query))
        return resp.suggestions
    }

    // MARK: - Video

    func video(id: String) async throws -> VideoDetail {
        try await fetch(endpoint: .video(id: id))
    }

    func annotations(id: String, source: AnnotationSource = .archive) async throws -> Data {
        try await fetchRaw(endpoint: .annotations(id: id, source: source.rawValue))
    }

    func captions(id: String) async throws -> CaptionsResponse {
        try await fetch(endpoint: .captions(id: id, label: nil))
    }

    func captionWebVTT(id: String, label: String) async throws -> String {
        let data = try await fetchRaw(endpoint: .captions(id: id, label: label))
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Comments

    func comments(videoId: String, sortBy: CommentSort = .top, source: CommentSource = .youtube) async throws -> CommentsResponse {
        try await fetch(endpoint: .comments(videoId: videoId, sortBy: sortBy.rawValue, continuation: nil, source: source.rawValue))
    }

    func moreComments(videoId: String, continuation: String) async throws -> CommentsResponse {
        try await fetch(endpoint: .comments(videoId: videoId, sortBy: nil, continuation: continuation, source: nil))
    }

    // MARK: - Playlists / Mixes / Hashtag

    func playlists(id: String, page: Int = 1) async throws -> PlaylistDetail {
        try await fetch(endpoint: .playlists(id: id, page: page))
    }

    func mixes(id: String) async throws -> Mix {
        try await fetch(endpoint: .mixes(id: id))
    }

    func hashtag(tag: String, page: Int = 1) async throws -> [VideoObject] {
        try await fetch(endpoint: .hashtag(tag: tag, page: page))
    }

    func resolveURL(url: String) async throws -> ResolveURLResponse {
        try await fetch(endpoint: .resolveURL(url: url))
    }

    func clips(id: String) async throws -> ClipResponse {
        try await fetch(endpoint: .clips(id: id))
    }

    // MARK: - Channel

    func channel(id: String) async throws -> ChannelDetail {
        try await fetch(endpoint: .channel(id: id))
    }

    func channelVideos(id: String, page: Int = 1, sortBy: ChannelVideoSort = .newest) async throws -> ChannelVideosResponse {
        try await fetch(endpoint: .channelVideos(id: id, page: page, continuation: nil, sortBy: sortBy.rawValue))
    }

    func channelShorts(id: String, sortBy: ChannelVideoSort = .newest, continuation: String? = nil) async throws -> ChannelVideosResponse {
        try await fetch(endpoint: .channelShorts(id: id, continuation: continuation, sortBy: sortBy.rawValue))
    }

    func channelStreams(id: String, sortBy: ChannelVideoSort = .newest, continuation: String? = nil) async throws -> ChannelVideosResponse {
        try await fetch(endpoint: .channelStreams(id: id, continuation: continuation, sortBy: sortBy.rawValue))
    }

    func channelPlaylists(id: String, sortBy: PlaylistSort = .last, continuation: String? = nil) async throws -> ChannelPlaylistsResponse {
        try await fetch(endpoint: .channelPlaylists(id: id, continuation: continuation, sortBy: sortBy.rawValue))
    }

    func channelRelated(id: String, continuation: String? = nil) async throws -> ChannelRelatedResponse {
        try await fetch(endpoint: .channelRelated(id: id, continuation: continuation))
    }

    func channelSearch(id: String, query: String, page: Int = 1) async throws -> [SearchResult] {
        try await fetch(endpoint: .channelSearch(id: id, query: query, page: page))
    }

    func channelCommunity(id: String, continuation: String? = nil) async throws -> CommunityResponse {
        try await fetch(endpoint: .channelCommunity(id: id, continuation: continuation))
    }

    func post(id: String, ucid: String? = nil) async throws -> CommunityResponse {
        try await fetch(endpoint: .post(id: id, ucid: ucid))
    }

    func postComments(id: String, ucid: String, sortBy: CommentSort = .top) async throws -> CommentsResponse {
        try await fetch(endpoint: .postComments(id: id, ucid: ucid, sortBy: sortBy.rawValue))
    }

    // MARK: - Instance health

    func testInstance(_ instance: String) async -> Result<(String, Int), Error> {
        let base = instance.hasSuffix("/") ? String(instance.dropLast()) : instance
        guard let url = URL(string: base + "/api/v1/trending?region=US") else {
            return .failure(APIError.invalidURL)
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let start = Date()
        do {
            let (_, response) = try await session.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return .failure(APIError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1))
            }
            return .success((instance, Int(Date().timeIntervalSince(start) * 1000)))
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Cache

    func clearCache() async {
        await cache.clear()
    }
}
