import Foundation

final class MockInvidiousAPIClient: InvidiousAPIProtocol {
    let defaultInstances = ["https://yewtu.be"]
    let instances: [String] = ["https://yewtu.be"]
    let primaryInstance: String = "https://yewtu.be"

    private let delay: UInt64

    init(delay: UInt64 = 0) {
        self.delay = delay
    }

    private func simulateDelay() async {
        if delay > 0 { try? await Task.sleep(nanoseconds: delay) }
    }

    func stats() async throws -> InstanceStats {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func trending(type: TrendingType, region: String) async throws -> [VideoObject] {
        try await simulateDelay()
        return [.mockVideo, .mockVideo2]
    }

    func popular() async throws -> [VideoObject] {
        try await simulateDelay()
        return [.mockVideo]
    }

    func search(query: String, page: Int, sort: SearchSort, duration: DurationFilter?,
                date: DateFilter?, type: SearchType, features: [FeatureFilter], region: String) async throws -> [SearchResult] {
        try await simulateDelay()
        return [.video(.mockVideo), .video(.mockVideo2)]
    }

    func searchSuggestions(query: String) async throws -> [String] {
        try await simulateDelay()
        return ["\(query) tutorial", "\(query) review", "\(query) 2025"]
    }

    func video(id: String) async throws -> VideoDetail {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func annotations(id: String, source: AnnotationSource) async throws -> Data {
        try await simulateDelay()
        return Data()
    }

    func captions(id: String) async throws -> CaptionsResponse {
        try await simulateDelay()
        return CaptionsResponse(captions: [])
    }

    func captionWebVTT(id: String, label: String) async throws -> String {
        try await simulateDelay()
        return ""
    }

    func comments(videoId: String, sortBy: CommentSort, source: CommentSource) async throws -> CommentsResponse {
        try await simulateDelay()
        return CommentsResponse(comments: [], commentCount: 0, continuation: nil, videoId: videoId)
    }

    func moreComments(videoId: String, continuation: String) async throws -> CommentsResponse {
        try await simulateDelay()
        return CommentsResponse(comments: [], commentCount: 0, continuation: nil, videoId: videoId)
    }

    func playlists(id: String, page: Int) async throws -> PlaylistDetail {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func mixes(id: String) async throws -> Mix {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func hashtag(tag: String, page: Int) async throws -> [VideoObject] {
        try await simulateDelay()
        return []
    }

    func resolveURL(url: String) async throws -> ResolveURLResponse {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func clips(id: String) async throws -> ClipResponse {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func channel(id: String) async throws -> ChannelDetail {
        try await simulateDelay()
        throw APIError.noInstances
    }

    func channelVideos(id: String, page: Int, sortBy: ChannelVideoSort) async throws -> ChannelVideosResponse {
        try await simulateDelay()
        return ChannelVideosResponse(videos: [.mockVideo, .mockVideo2], continuation: nil)
    }

    func channelShorts(id: String, sortBy: ChannelVideoSort, continuation: String?) async throws -> ChannelVideosResponse {
        try await simulateDelay()
        return ChannelVideosResponse(videos: [], continuation: nil)
    }

    func channelStreams(id: String, sortBy: ChannelVideoSort, continuation: String?) async throws -> ChannelVideosResponse {
        try await simulateDelay()
        return ChannelVideosResponse(videos: [], continuation: nil)
    }

    func channelPlaylists(id: String, sortBy: PlaylistSort, continuation: String?) async throws -> ChannelPlaylistsResponse {
        try await simulateDelay()
        return ChannelPlaylistsResponse(playlists: [], continuation: nil)
    }

    func channelRelated(id: String, continuation: String?) async throws -> ChannelRelatedResponse {
        try await simulateDelay()
        return ChannelRelatedResponse(relatedChannels: [], continuation: nil)
    }

    func channelSearch(id: String, query: String, page: Int) async throws -> [SearchResult] {
        try await simulateDelay()
        return []
    }

    func channelCommunity(id: String, continuation: String?) async throws -> CommunityResponse {
        try await simulateDelay()
        return CommunityResponse(authorId: id, comments: [], continuation: nil)
    }

    func post(id: String, ucid: String?) async throws -> CommunityResponse {
        try await simulateDelay()
        return CommunityResponse(authorId: ucid, comments: [], continuation: nil)
    }

    func postComments(id: String, ucid: String, sortBy: CommentSort) async throws -> CommentsResponse {
        try await simulateDelay()
        return CommentsResponse(comments: [], commentCount: 0, continuation: nil, videoId: nil)
    }

    func testInstance(_ instance: String) async -> Result<(String, Int), Error> {
        try? await simulateDelay()
        return .success((instance, 42))
    }

    func findFastestInstance(among candidates: [String]) async -> [(instance: String, latencyMs: Int)] {
        try? await simulateDelay()
        return candidates.map { ($0, Int.random(in: 10...200)) }.sorted { $0.1 < $1.1 }
    }

    func clearCache() async {}
}

// MARK: - Mock data helpers

private extension VideoObject {
    static let mockVideo = VideoObject(
        videoId: "dQw4w9WgXcQ",
        title: "Rick Astley - Never Gonna Give You Up",
        author: "Rick Astley",
        authorId: "UCuAXFkgsw1L7xaCfnd5JJOw",
        authorVerified: true,
        videoThumbnails: [Thumbnail(url: "https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg", width: 320, height: 180)],
        description: "The official video for Rick Astley's classic...",
        viewCount: 1_500_000_000,
        viewCountText: "1.5B views",
        lengthSeconds: 212,
        publishedText: "15 years ago"
    )

    static let mockVideo2 = VideoObject(
        videoId: "jNQXAC9IVRw",
        title: "Me at the zoo",
        author: "jawed",
        authorId: "UC4QobU6STFB0P71PMvkh2zw",
        authorVerified: true,
        videoThumbnails: [Thumbnail(url: "https://i.ytimg.com/vi/jNQXAC9IVRw/mqdefault.jpg", width: 320, height: 180)],
        description: "The first video ever uploaded to YouTube.",
        viewCount: 300_000_000,
        viewCountText: "300M views",
        lengthSeconds: 19,
        publishedText: "19 years ago"
    )
}
