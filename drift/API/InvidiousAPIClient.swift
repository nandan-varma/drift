import Foundation
import OSLog

private let log = Logger(subsystem: "com.nandanvarma.drift", category: "APIClient")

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

    private func fetchData(endpoint: APIEndpoint) async throws -> Data {
        let allInstances = instances
        guard !allInstances.isEmpty else { throw APIError.noInstances }
        let timeout = AppSettings.shared.requestTimeout
        let baseURLs = allInstances.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
        log.debug("fetchData path=\(endpoint.path) instances=\(baseURLs.count) timeout=\(timeout)")

        return try await withThrowingTaskGroup(of: (String, Data).self) { group in
            for base in baseURLs {
                guard let url = buildURL(base: base, endpoint: endpoint) else { continue }
                group.addTask {
                    var req = URLRequest(url: url, timeoutInterval: timeout)
                    req.cachePolicy = .reloadIgnoringLocalCacheData
                    let start = Date()
                    let (data, response) = try await self.session.data(for: req)
                    let ms = Int(Date().timeIntervalSince(start) * 1000)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                        log.warning("instance \(base) returned HTTP \(code) for \(endpoint.path) (\(ms)ms)")
                        throw APIError.badStatus(code)
                    }
                    log.debug("instance \(base) OK for \(endpoint.path) (\(ms)ms)")
                    return (base, data)
                }
            }
            var lastError: Error = APIError.noInstances
            var tried = 0
            while let result = await group.nextResult() {
                tried += 1
                switch result {
                case .success(let (base, data)):
                    log.debug("winner instance=\(base) for \(endpoint.path) (tried \(tried)/\(baseURLs.count))")
                    group.cancelAll()
                    return data
                case .failure(let error):
                    if error is CancellationError { continue }
                    lastError = error
                }
            }
            log.error("all instances failed for \(endpoint.path): \(lastError.localizedDescription)")
            throw lastError
        }
    }

    private func fetch<T: Decodable>(_ type: T.Type = T.self, endpoint: APIEndpoint) async throws -> T {
        let key = cacheKey(for: endpoint)
        if endpoint.defaultTTL > 0,
           let data = await cache.get(key),
           let decoded = try? decoder.decode(T.self, from: data) {
            log.debug("cache hit key=\(key)")
            return decoded
        }
        log.debug("cache miss key=\(key)")
        let data = try await fetchData(endpoint: endpoint)
        guard let decoded = try? decoder.decode(T.self, from: data) else {
            log.error("decode failed for key=\(key)")
            throw APIError.decodingFailed
        }
        if endpoint.defaultTTL > 0 {
            await cache.set(key, data: data, ttl: endpoint.defaultTTL)
        }
        return decoded
    }

    private func fetchRaw(endpoint: APIEndpoint) async throws -> Data {
        try await fetchData(endpoint: endpoint)
    }

    private func buildURL(base: String, endpoint: APIEndpoint) -> URL? {
        guard var components = URLComponents(string: base + endpoint.path) else { return nil }
        let items = endpoint.queryItems
        if !items.isEmpty { components.queryItems = items }
        return components.url
    }

    private func cacheKey(for endpoint: APIEndpoint) -> String {
        let base = endpoint.path
        let items = endpoint.queryItems
        if items.isEmpty { return base }
        let query = items.map { "\($0.name)=\($0.value ?? "")" }.sorted().joined(separator: "&")
        return "\(base)?\(query)"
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
        let result: VideoDetail? = await withTaskGroup(of: VideoDetail?.self) { group in
            group.addTask { try? await self.fetch(endpoint: .video(id: id)) }
            group.addTask { try? await YtDlpBridge.videoDetail(for: id) }
            for await r in group {
                if let detail = r {
                    group.cancelAll()
                    log.debug("video detail resolved id=\(id)")
                    return detail
                }
            }
            return nil
        }
        guard let detail = result else {
            log.error("video detail failed: both Invidious and yt-dlp returned nil id=\(id)")
            throw APIError.noInstances
        }
        return detail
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
        let result: CommentsResponse? = await withTaskGroup(of: CommentsResponse?.self) { group in
            group.addTask { try? await self.fetch(endpoint: .comments(videoId: videoId, sortBy: sortBy.rawValue, continuation: nil, source: source.rawValue)) }
            group.addTask { try? await YtDlpBridge.comments(for: videoId) }
            for await r in group {
                if let resp = r { group.cancelAll(); return resp }
            }
            return nil
        }
        guard let resp = result else {
            log.error("comments failed: all sources returned nil id=\(videoId)")
            throw APIError.noInstances
        }
        return resp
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
                let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                log.warning("testInstance \(instance) returned HTTP \(code)")
                return .failure(APIError.badStatus(code))
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("testInstance \(instance) OK (\(ms)ms)")
            return .success((instance, ms))
        } catch {
            log.warning("testInstance \(instance) error: \(error.localizedDescription)")
            return .failure(error)
        }
    }

    func findFastestInstance(among candidates: [String] = []) async -> [(instance: String, latencyMs: Int)] {
        let targets = candidates.isEmpty ? defaultInstances : candidates
        return await withTaskGroup(of: (String, Int?)?.self) { group in
            for inst in targets {
                group.addTask {
                    let base = inst.hasSuffix("/") ? String(inst.dropLast()) : inst
                    guard let url = URL(string: base + "/api/v1/stats") else { return nil }
                    var req = URLRequest(url: url, timeoutInterval: 5)
                    req.cachePolicy = .reloadIgnoringLocalCacheData
                    let start = Date()
                    do {
                        let (_, response) = try await self.session.data(for: req)
                        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                        return (inst, Int(Date().timeIntervalSince(start) * 1000))
                    } catch {
                        return nil
                    }
                }
            }
            var results: [(String, Int)] = []
            for await result in group {
                if let (inst, ms) = result, let ms { results.append((inst, ms)) }
            }
            return results.sorted { $0.1 < $1.1 }
        }
    }

    // MARK: - Cache

    func clearCache() async {
        await cache.clear()
    }
}
