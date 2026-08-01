import Foundation

final class InvidiousAPIClient: InvidiousAPIProtocol {
    static let shared = InvidiousAPIClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let cache = APICache()

    private let tierSize = 3

    init(session: URLSession = .shared, decoder: JSONDecoder = .init()) {
        self.session = session
        self.decoder = decoder
        Task { await InstanceDirectory.shared.refreshIfNeeded() }
    }

    var defaultInstances: [String] { InstanceDirectory.shared.current }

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
        let requestId = UUID().uuidString.prefix(8)
        let group = endpoint.healthGroup
        let allInstances = instances
        guard !allInstances.isEmpty else { throw APIError.noInstances }
        let timeout = AppSettings.shared.requestTimeout
        let baseURLs = allInstances.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
        let ordered = await InstanceHealthStore.shared.order(baseURLs, group: group)
        let overallStart = DispatchTime.now()

        DriftLog.api.info("fetch[\(requestId)] START path=\(endpoint.path) group=\(group) candidates=\(ordered.count)")

        let tier1 = Array(ordered.prefix(tierSize))
        let tier2 = Array(ordered.dropFirst(tierSize))

        if let data = try await raceInstances(tier1, endpoint: endpoint, group: group, timeout: timeout, requestId: requestId) {
            logOverall(requestId: requestId, endpoint: endpoint, start: overallStart, tier: 1, bytes: data.count)
            return data
        }
        guard !tier2.isEmpty else {
            let ms = elapsedMs(since: overallStart)
            DriftLog.api.error("fetch[\(requestId)] FAILED path=\(endpoint.path) all \(ordered.count) instances failed (\(ms)ms)")
            throw APIError.noInstances
        }
        DriftLog.api.warning("fetch[\(requestId)] tier1 (\(tier1.count)) exhausted for path=\(endpoint.path), trying \(tier2.count) more")
        let tier2Timeout = min(timeout, 5)
        if let data = try await raceInstances(tier2, endpoint: endpoint, group: group, timeout: tier2Timeout, requestId: requestId) {
            logOverall(requestId: requestId, endpoint: endpoint, start: overallStart, tier: 2, bytes: data.count)
            return data
        }
        let ms = elapsedMs(since: overallStart)
        DriftLog.api.error("fetch[\(requestId)] FAILED path=\(endpoint.path) all \(ordered.count) instances failed (\(ms)ms)")
        throw APIError.noInstances
    }

    private func raceInstances(
        _ bases: [String], endpoint: APIEndpoint, group: String, timeout: TimeInterval, requestId: Substring
    ) async throws -> Data? {
        guard !bases.isEmpty else { return nil }
        return await withThrowingTaskGroup(of: (String, Data)?.self) { taskGroup in
            for base in bases {
                guard let url = buildURL(base: base, endpoint: endpoint) else { continue }
                taskGroup.addTask {
                    var req = URLRequest(url: url, timeoutInterval: timeout)
                    req.cachePolicy = .reloadIgnoringLocalCacheData
                    let start = DispatchTime.now()
                    do {
                        let (data, response) = try await self.dataWithDeadline(for: req, timeout: timeout)
                        let ms = self.elapsedMs(since: start)
                        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                            await InstanceHealthStore.shared.record(base, group: group, success: false, latencyMs: ms)
                            DriftLog.api.warning("fetch[\(requestId)] attempt instance=\(base) path=\(endpoint.path) status=\(code) ms=\(ms) FAIL")
                            return nil
                        }
                        guard !endpoint.expectsJSON || Self.looksLikeJSON(data) else {
                            await InstanceHealthStore.shared.record(base, group: group, success: false, latencyMs: ms)
                            DriftLog.api.warning(
                                "fetch[\(requestId)] instance=\(base) path=\(endpoint.path) ms=\(ms) non-JSON body (anti-bot challenge?) FAIL"
                            )
                            return nil
                        }
                        await InstanceHealthStore.shared.record(base, group: group, success: true, latencyMs: ms)
                        DriftLog.api.debug("fetch[\(requestId)] attempt instance=\(base) path=\(endpoint.path) status=200 ms=\(ms) bytes=\(data.count) OK")
                        return (base, data)
                    } catch {
                        let ms = self.elapsedMs(since: start)
                        guard !Self.isCancellation(error) else {
                            DriftLog.api.debug("fetch[\(requestId)] instance=\(base) path=\(endpoint.path) ms=\(ms) cancelled (superseded)")
                            return nil
                        }
                        await InstanceHealthStore.shared.record(base, group: group, success: false, latencyMs: ms)
                        DriftLog.api.warning(
                            "fetch[\(requestId)] instance=\(base) path=\(endpoint.path) ms=\(ms) error=\(error.localizedDescription) FAIL"
                        )
                        return nil
                    }
                }
            }
            var winner: (String, Data)?
            while let result = await taskGroup.nextResult() {
                if case .success(let value) = result, let value {
                    winner = value
                    taskGroup.cancelAll()
                    break
                }
            }
            if let (base, _) = winner {
                DriftLog.api.debug("fetch[\(requestId)] winner=\(base) path=\(endpoint.path)")
            }
            return winner?.1
        }
    }

    private func logOverall(requestId: Substring, endpoint: APIEndpoint, start: DispatchTime, tier: Int, bytes: Int) {
        let ms = elapsedMs(since: start)
        DriftLog.api.info("fetch[\(requestId)] DONE path=\(endpoint.path) tier=\(tier) bytes=\(bytes) totalMs=\(ms)")
    }

    private func elapsedMs(since start: DispatchTime) -> Int {
        Int(Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000)
    }

    static func looksLikeJSON(_ data: Data) -> Bool {
        guard let first = data.first(where: { $0 != 0x20 && $0 != 0x09 && $0 != 0x0A && $0 != 0x0D }) else { return false }
        return first == 0x7B || first == 0x5B
    }

    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    private func dataWithDeadline(for req: URLRequest, timeout: TimeInterval) async throws -> (Data, URLResponse) {
        try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            group.addTask { try await self.session.data(for: req) }
            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw APIError.timeout
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw APIError.timeout }
            return result
        }
    }

    private func fetch<T: Decodable>(_ type: T.Type = T.self, endpoint: APIEndpoint) async throws -> T {
        let key = cacheKey(for: endpoint)
        let start = DispatchTime.now()
        if endpoint.defaultTTL > 0,
           let data = await cache.get(key),
           let decoded = try? decoder.decode(T.self, from: data) {
            DriftLog.api.debug("cache HIT key=\(key) ms=\(elapsedMs(since: start))")
            return decoded
        }
        let data = try await fetchData(endpoint: endpoint)
        let decodeStart = DispatchTime.now()
        guard let decoded = try? decoder.decode(T.self, from: data) else {
            DriftLog.api.error("decode FAILED key=\(key) type=\(T.self) bytes=\(data.count)")
            throw APIError.decodingFailed
        }
        DriftLog.api.debug("cache MISS key=\(key) decodeMs=\(elapsedMs(since: decodeStart)) totalMs=\(elapsedMs(since: start))")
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

    func cacheKey(for endpoint: APIEndpoint) -> String {
        let base = endpoint.path
        let items = endpoint.queryItems
        if items.isEmpty { return base }
        let query = items.map { "\($0.name)=\($0.value ?? "")" }.sorted().joined(separator: "&")
        return "\(base)?\(query)"
    }

    private func cachedData(for endpoint: APIEndpoint) async -> Data? {
        guard endpoint.defaultTTL > 0 else { return nil }
        return await cache.get(cacheKey(for: endpoint))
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
        if let data = await cachedData(for: .video(id: id)),
           let cached = try? decoder.decode(VideoDetail.self, from: data) {
            DriftLog.api.debug("video detail cache HIT id=\(id)")
            return cached
        }
        let result: VideoDetail? = await withTaskGroup(of: VideoDetail?.self) { group in
            group.addTask {
                guard let detail = try? await self.fetch(VideoDetail.self, endpoint: .video(id: id)),
                      !detail.videoId.isEmpty, !detail.title.isEmpty else { return nil }
                return detail
            }
            group.addTask { try? await YtDlpBridge.videoDetail(for: id) }
            for await r in group {
                if let detail = r {
                    group.cancelAll()
                    DriftLog.api.debug("video detail resolved id=\(id)")
                    return detail
                }
            }
            return nil
        }
        guard let detail = result else {
            DriftLog.api.error("video detail failed: both Invidious and yt-dlp returned nil id=\(id)")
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
        if let data = await cachedData(for: .comments(videoId: videoId, sortBy: sortBy.rawValue, continuation: nil, source: source.rawValue)),
           let cached = try? decoder.decode(CommentsResponse.self, from: data) {
            DriftLog.api.debug("comments cache HIT id=\(videoId)")
            return cached
        }
        let result: CommentsResponse? = await withTaskGroup(of: CommentsResponse?.self) { group in
            group.addTask { try? await self.fetch(endpoint: .comments(videoId: videoId, sortBy: sortBy.rawValue, continuation: nil, source: source.rawValue)) }
            group.addTask { try? await YtDlpBridge.comments(for: videoId) }
            for await r in group {
                if let resp = r { group.cancelAll(); return resp }
            }
            return nil
        }
        guard let resp = result else {
            DriftLog.api.error("comments failed: all sources returned nil id=\(videoId)")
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
        if let data = await cachedData(for: .channel(id: id)),
           let cached = try? decoder.decode(ChannelDetail.self, from: data) {
            DriftLog.api.debug("channel detail cache HIT id=\(id)")
            return cached
        }
        let result: ChannelDetail? = await withTaskGroup(of: ChannelDetail?.self) { group in
            group.addTask {
                guard let detail = try? await self.fetch(ChannelDetail.self, endpoint: .channel(id: id)),
                      !detail.authorId.isEmpty, !detail.author.isEmpty else { return nil }
                return detail
            }
            group.addTask { try? await YtDlpBridge.channelDetail(for: id) }
            for await r in group {
                if let detail = r {
                    group.cancelAll()
                    DriftLog.api.debug("channel detail resolved id=\(id)")
                    return detail
                }
            }
            return nil
        }
        guard let detail = result else {
            DriftLog.api.error("channel detail failed: both Invidious and yt-dlp returned nil id=\(id)")
            throw APIError.noInstances
        }
        return detail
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
                DriftLog.api.warning("testInstance \(instance) returned HTTP \(code)")
                return .failure(APIError.badStatus(code))
            }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            DriftLog.api.debug("testInstance \(instance) OK (\(ms)ms)")
            return .success((instance, ms))
        } catch {
            DriftLog.api.warning("testInstance \(instance) error: \(error.localizedDescription)")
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
