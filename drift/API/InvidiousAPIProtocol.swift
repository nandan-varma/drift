import Foundation
import SwiftUI

// MARK: - Typed query parameter enums

enum TrendingType: String, CaseIterable {
    case `default`, music, gaming, news, movies
}

enum SearchSort: String {
    case relevance, uploadDate = "upload_date", viewCount = "view_count", rating
}

enum DurationFilter: String {
    case short, medium, long
}

enum DateFilter: String {
    case hour, today, week, month, year
}

enum SearchType: String {
    case video, channel, playlist, movie, show, all
}

enum FeatureFilter: String {
    case hd, subtitles, creativeCommons = "creative_commons", threeD = "3d", live, purchased
    case fourK = "4k", threeSixty = "360", location, hdr, vr180
}

enum CommentSort: String, CaseIterable {
    case top, new
    var label: String { self == .top ? "Top" : "Newest" }
}

enum CommentSource: String {
    case youtube, reddit
}

enum ChannelVideoSort: String {
    case newest, popular, oldest
}

enum PlaylistSort: String {
    case oldest, newest, last
}

enum AnnotationSource: String {
    case archive, youtube
}

enum VideoSort: String {
    case relevance, views, rating, uploadDate = "upload_date"
}

// MARK: - Protocol

protocol InvidiousAPIProtocol {
    var instances: [String] { get }
    var primaryInstance: String { get }
    var defaultInstances: [String] { get }
    // MARK: - Stats
    func stats() async throws -> InstanceStats
    // MARK: - Trending / Popular
    func trending(type: TrendingType, region: String) async throws -> [VideoObject]
    func popular() async throws -> [VideoObject]
    // MARK: - Search
    func search(query: String, page: Int, sort: SearchSort, duration: DurationFilter?,
                date: DateFilter?, type: SearchType, features: [FeatureFilter], region: String) async throws -> [SearchResult]
    func searchSuggestions(query: String) async throws -> [String]
    // MARK: - Video
    func video(id: String) async throws -> VideoDetail
    func annotations(id: String, source: AnnotationSource) async throws -> Data
    func captions(id: String) async throws -> CaptionsResponse
    func captionWebVTT(id: String, label: String) async throws -> String
    // MARK: - Comments
    func comments(videoId: String, sortBy: CommentSort, source: CommentSource) async throws -> CommentsResponse
    func moreComments(videoId: String, continuation: String) async throws -> CommentsResponse
    // MARK: - Playlists / Mixes / Hashtag
    func playlists(id: String, page: Int) async throws -> PlaylistDetail
    func mixes(id: String) async throws -> Mix
    func hashtag(tag: String, page: Int) async throws -> [VideoObject]
    func resolveURL(url: String) async throws -> ResolveURLResponse
    func clips(id: String) async throws -> ClipResponse
    // MARK: - Channel
    func channel(id: String) async throws -> ChannelDetail
    func channelVideos(id: String, page: Int, sortBy: ChannelVideoSort) async throws -> ChannelVideosResponse
    func channelShorts(id: String, sortBy: ChannelVideoSort, continuation: String?) async throws -> ChannelVideosResponse
    func channelStreams(id: String, sortBy: ChannelVideoSort, continuation: String?) async throws -> ChannelVideosResponse
    func channelPlaylists(id: String, sortBy: PlaylistSort, continuation: String?) async throws -> ChannelPlaylistsResponse
    func channelRelated(id: String, continuation: String?) async throws -> ChannelRelatedResponse
    func channelSearch(id: String, query: String, page: Int) async throws -> [SearchResult]
    func channelCommunity(id: String, continuation: String?) async throws -> CommunityResponse
    func post(id: String, ucid: String?) async throws -> CommunityResponse
    func postComments(id: String, ucid: String, sortBy: CommentSort) async throws -> CommentsResponse
    // MARK: - Instance health
    func testInstance(_ instance: String) async -> Result<(String, Int), Error>
    func findFastestInstance(among: [String]) async -> [(instance: String, latencyMs: Int)]
    // MARK: - Cache
    func clearCache() async
}

// MARK: - Environment injection

private struct APIClientKey: EnvironmentKey {
    static let defaultValue: InvidiousAPIProtocol = InvidiousAPIClient.shared
}

extension EnvironmentValues {
    var apiClient: InvidiousAPIProtocol {
        get { self[APIClientKey.self] }
        set { self[APIClientKey.self] = newValue }
    }
}
