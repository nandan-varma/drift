import Foundation

enum APIEndpoint {
    case stats
    case trending(region: String, type: String)
    case popular
    case search(query: String, page: Int, sort: String, duration: String, date: String, type: String, features: String, region: String)
    case searchSuggestions(query: String)
    case video(id: String)
    case annotations(id: String, source: String)
    case comments(videoId: String, sortBy: String?, continuation: String?, source: String?)
    case captions(id: String, label: String?)
    case playlists(id: String, page: Int)
    case mixes(id: String)
    case hashtag(tag: String, page: Int)
    case resolveURL(url: String)
    case clips(id: String)
    case channel(id: String)
    case channelVideos(id: String, page: Int?, continuation: String?, sortBy: String?)
    case channelShorts(id: String, continuation: String?, sortBy: String?)
    case channelStreams(id: String, continuation: String?, sortBy: String?)
    case channelPlaylists(id: String, continuation: String?, sortBy: String?)
    case channelRelated(id: String, continuation: String?)
    case channelCommunity(id: String, continuation: String?)
    case channelSearch(id: String, query: String, page: Int)
    case post(id: String, ucid: String?)
    case postComments(id: String, ucid: String, sortBy: String)
    case instanceTrending(instance: String)

    var method: String { "GET" }

    var path: String {
        switch self {
        case .stats: return "/api/v1/stats"
        case .trending: return "/api/v1/trending"
        case .popular: return "/api/v1/popular"
        case .search: return "/api/v1/search"
        case .searchSuggestions: return "/api/v1/search/suggestions"
        case .video(let id): return "/api/v1/videos/\(id)"
        case .annotations(let id, _): return "/api/v1/annotations/\(id)"
        case .comments(let videoId, _, _, _): return "/api/v1/comments/\(videoId)"
        case .captions(let id, _): return "/api/v1/captions/\(id)"
        case .playlists(let id, _): return "/api/v1/playlists/\(id)"
        case .mixes(let id): return "/api/v1/mixes/\(id)"
        case .hashtag(let tag, _): return "/api/v1/hashtag/\(tag)"
        case .resolveURL: return "/api/v1/resolveurl"
        case .clips: return "/api/v1/clips"
        case .channel(let id): return "/api/v1/channels/\(id)"
        case .channelVideos(let id, _, _, _): return "/api/v1/channels/\(id)/videos"
        case .channelShorts(let id, _, _): return "/api/v1/channels/\(id)/shorts"
        case .channelStreams(let id, _, _): return "/api/v1/channels/\(id)/streams"
        case .channelPlaylists(let id, _, _): return "/api/v1/channels/\(id)/playlists"
        case .channelRelated(let id, _): return "/api/v1/channels/\(id)/channels"
        case .channelCommunity(let id, _): return "/api/v1/channels/\(id)/community"
        case .channelSearch(let id, _, _): return "/api/v1/channels/\(id)/search"
        case .post(let id, _): return "/api/v1/post/\(id)"
        case .postComments(let id, _, _): return "/api/v1/post/\(id)/comments"
        case .instanceTrending(let inst): return "\(inst)/api/v1/trending"
        }
    }

    var queryItems: [URLQueryItem] {
        switch self {
        case .trending(let region, let type):
            var items = [URLQueryItem(name: "region", value: region)]
            if !type.isEmpty, type != "default" {
                items.append(URLQueryItem(name: "type", value: type))
            }
            return items
        case .search(let q, let page, let sort, let duration, let date, let type, let features, let region):
            var items: [URLQueryItem] = [
                URLQueryItem(name: "q", value: q),
                URLQueryItem(name: "page", value: "\(page)"),
                URLQueryItem(name: "type", value: type),
                URLQueryItem(name: "region", value: region)
            ]
            if sort != "relevance" { items.append(URLQueryItem(name: "sort", value: sort)) }
            if !duration.isEmpty { items.append(URLQueryItem(name: "duration", value: duration)) }
            if !date.isEmpty { items.append(URLQueryItem(name: "date", value: date)) }
            if !features.isEmpty { items.append(URLQueryItem(name: "features", value: features)) }
            return items
        case .searchSuggestions(let q):
            return [URLQueryItem(name: "q", value: q)]
        case .annotations(_, let source):
            return [URLQueryItem(name: "source", value: source)]
        case .comments(_, let sortBy, let continuation, let source):
            var items: [URLQueryItem] = []
            if let s = sortBy { items.append(URLQueryItem(name: "sort_by", value: s)) }
            if let c = continuation { items.append(URLQueryItem(name: "continuation", value: c)) }
            if let s = source { items.append(URLQueryItem(name: "source", value: s)) }
            return items
        case .captions(_, let label):
            if let l = label { return [URLQueryItem(name: "label", value: l)] }
            return []
        case .playlists(_, let page):
            return [URLQueryItem(name: "page", value: "\(page)")]
        case .hashtag(_, let page):
            return [URLQueryItem(name: "page", value: "\(page)")]
        case .resolveURL(let url):
            return [URLQueryItem(name: "url", value: url)]
        case .clips(let id):
            return [URLQueryItem(name: "id", value: id)]
        case .channelVideos(_, let page, let continuation, let sortBy):
            return channelListParams(page: page, continuation: continuation, sortBy: sortBy)
        case .channelShorts(_, let continuation, let sortBy):
            return channelListParams(page: nil, continuation: continuation, sortBy: sortBy)
        case .channelStreams(_, let continuation, let sortBy):
            return channelListParams(page: nil, continuation: continuation, sortBy: sortBy)
        case .channelPlaylists(_, let continuation, let sortBy):
            return channelListParams(page: nil, continuation: continuation, sortBy: sortBy)
        case .channelRelated(_, let continuation):
            return continuation.map { [URLQueryItem(name: "continuation", value: $0)] } ?? []
        case .channelCommunity(_, let continuation):
            return continuation.map { [URLQueryItem(name: "continuation", value: $0)] } ?? []
        case .channelSearch(_, let q, let page):
            return [URLQueryItem(name: "q", value: q), URLQueryItem(name: "page", value: "\(page)")]
        case .post(_, let ucid):
            return ucid.map { [URLQueryItem(name: "ucid", value: $0)] } ?? []
        case .postComments(_, let ucid, let sortBy):
            return [
                URLQueryItem(name: "ucid", value: ucid),
                URLQueryItem(name: "sort_by", value: sortBy)
            ]
        case .instanceTrending:
            return [URLQueryItem(name: "region", value: "US")]
        default:
            return []
        }
    }

    private func channelListParams(page: Int?, continuation: String?, sortBy: String?) -> [URLQueryItem] {
        if let c = continuation {
            return [URLQueryItem(name: "continuation", value: c)]
        }
        var items: [URLQueryItem] = []
        if let p = page { items.append(URLQueryItem(name: "page", value: "\(p)")) }
        if let s = sortBy { items.append(URLQueryItem(name: "sort_by", value: s)) }
        return items
    }

    var expectsJSON: Bool {
        switch self {
        case .annotations: return false
        case .captions(_, let label): return label == nil
        default: return true
        }
    }

    var healthGroup: String {
        switch self {
        case .video: return "videos"
        case .channel, .channelVideos, .channelShorts, .channelStreams,
             .channelPlaylists, .channelRelated, .channelCommunity, .channelSearch:
            return "channels"
        case .comments, .postComments: return "comments"
        case .captions, .annotations: return "captions"
        case .trending, .popular, .instanceTrending: return "discovery"
        case .search, .searchSuggestions: return "search"
        case .stats: return "stats"
        case .playlists, .mixes, .hashtag, .resolveURL, .clips, .post: return "general"
        }
    }

    var defaultTTL: TimeInterval {
        switch self {
        case .video: return 1800
        case .channel: return 1800
        case .trending, .popular: return 600
        case .channelVideos, .channelShorts, .channelStreams: return 600
        case .search: return 300
        case .comments: return 300
        case .channelPlaylists, .channelRelated, .channelCommunity: return 300
        case .post: return 300
        case .searchSuggestions: return 60
        case .stats: return 300
        case .captions, .annotations: return 3600
        case .playlists, .mixes, .hashtag, .resolveURL, .clips: return 600
        case .channelSearch: return 300
        case .postComments: return 300
        case .instanceTrending: return 0 // no cache
        }
    }
}
