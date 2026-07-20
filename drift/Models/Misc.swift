import Foundation

// MARK: - Instance Stats

struct InstanceStats: Decodable {
    let version: String
    let software: SoftwareInfo
    let openRegistrations: Bool
    let usage: UsageInfo
    let metadata: MetadataInfo
    let playback: PlaybackInfo?

    enum CodingKeys: String, CodingKey {
        case version, software, openRegistrations, usage, metadata, playback
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try c.decodeIfPresent(String.self, forKey: .version)) ?? ""
        software = (try c.decodeIfPresent(SoftwareInfo.self, forKey: .software)) ?? SoftwareInfo()
        openRegistrations = (try c.decodeIfPresent(Bool.self, forKey: .openRegistrations)) ?? false
        usage = (try c.decodeIfPresent(UsageInfo.self, forKey: .usage)) ?? UsageInfo()
        metadata = (try c.decodeIfPresent(MetadataInfo.self, forKey: .metadata)) ?? MetadataInfo()
        playback = try? c.decodeIfPresent(PlaybackInfo.self, forKey: .playback)
    }
}

struct SoftwareInfo: Decodable {
    let name: String
    let version: String
    let branch: String

    enum CodingKeys: String, CodingKey { case name, version, branch }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        version = (try c.decodeIfPresent(String.self, forKey: .version)) ?? ""
        branch = (try c.decodeIfPresent(String.self, forKey: .branch)) ?? ""
    }

    init() { self.name = ""; self.version = ""; self.branch = "" }
}

struct UsageInfo: Decodable {
    let users: UserStats

    enum CodingKeys: String, CodingKey { case users }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        users = (try c.decodeIfPresent(UserStats.self, forKey: .users)) ?? UserStats()
    }

    init() { self.users = UserStats() }
}

struct UserStats: Decodable {
    let total: Int
    let activeHalfyear: Int
    let activeMonth: Int

    enum CodingKeys: String, CodingKey { case total, activeHalfyear, activeMonth }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        total = (try c.decodeIfPresent(Int.self, forKey: .total)) ?? 0
        activeHalfyear = (try c.decodeIfPresent(Int.self, forKey: .activeHalfyear)) ?? 0
        activeMonth = (try c.decodeIfPresent(Int.self, forKey: .activeMonth)) ?? 0
    }

    init() { self.total = 0; self.activeHalfyear = 0; self.activeMonth = 0 }
}

struct MetadataInfo: Decodable {
    let updatedAt: Int64
    let lastChannelRefreshedAt: Int64

    enum CodingKeys: String, CodingKey { case updatedAt, lastChannelRefreshedAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = (try c.decodeIfPresent(Int64.self, forKey: .updatedAt)) ?? 0
        lastChannelRefreshedAt = (try c.decodeIfPresent(Int64.self, forKey: .lastChannelRefreshedAt)) ?? 0
    }

    init() { self.updatedAt = 0; self.lastChannelRefreshedAt = 0 }
}

struct PlaybackInfo: Decodable {
    let totalRequests: Int?
    let successfulRequests: Int?
    let ratio: Double?

    enum CodingKeys: String, CodingKey { case totalRequests, successfulRequests, ratio }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalRequests = try? c.decodeIfPresent(Int.self, forKey: .totalRequests)
        successfulRequests = try? c.decodeIfPresent(Int.self, forKey: .successfulRequests)
        ratio = try? c.decodeIfPresent(Double.self, forKey: .ratio)
    }
}

// MARK: - Captions

struct CaptionsResponse: Decodable {
    let captions: [Caption]
}

struct Caption: Decodable {
    let label: String
    let languageCode: String
    let url: String

    enum CodingKeys: String, CodingKey { case label, languageCode, url }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = (try c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        languageCode = (try c.decodeIfPresent(String.self, forKey: .languageCode)) ?? ""
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
    }

    init(label: String, languageCode: String, url: String?) {
        self.label = label; self.languageCode = languageCode; self.url = url ?? ""
    }
}

// MARK: - Resolve URL

struct ResolveURLResponse: Decodable {
    let browseId: String?
    let ucid: String?
    let videoId: String?
    let playlistId: String?
    let startTimeSeconds: String?
    let postId: String?
    let params: String?
    let pageType: String?

    enum CodingKeys: String, CodingKey {
        case browseId, ucid, videoId, playlistId, startTimeSeconds, postId, params, pageType
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        browseId = try? c.decodeIfPresent(String.self, forKey: .browseId)
        ucid = try? c.decodeIfPresent(String.self, forKey: .ucid)
        videoId = try? c.decodeIfPresent(String.self, forKey: .videoId)
        playlistId = try? c.decodeIfPresent(String.self, forKey: .playlistId)
        startTimeSeconds = try? c.decodeIfPresent(String.self, forKey: .startTimeSeconds)
        postId = try? c.decodeIfPresent(String.self, forKey: .postId)
        params = try? c.decodeIfPresent(String.self, forKey: .params)
        pageType = try? c.decodeIfPresent(String.self, forKey: .pageType)
    }
}

// MARK: - Clip

struct ClipResponse: Decodable {
    let startTime: Double
    let endTime: Double
    let clipTitle: String
    let video: VideoObject

    enum CodingKeys: String, CodingKey { case startTime, endTime, clipTitle, video }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        startTime = (try c.decodeIfPresent(Double.self, forKey: .startTime)) ?? 0
        endTime = (try c.decodeIfPresent(Double.self, forKey: .endTime)) ?? 0
        clipTitle = (try c.decodeIfPresent(String.self, forKey: .clipTitle)) ?? ""
        video = (try c.decodeIfPresent(VideoObject.self, forKey: .video)) ?? VideoObject(videoId: "")
    }
}

// MARK: - Search Suggestions

struct SearchSuggestionsResponse: Decodable {
    let query: String
    let suggestions: [String]

    enum CodingKeys: String, CodingKey { case query, suggestions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        query = (try c.decodeIfPresent(String.self, forKey: .query)) ?? ""
        suggestions = (try c.decodeIfPresent([String].self, forKey: .suggestions)) ?? []
    }
}

// MARK: - Channel Videos Response

struct ChannelVideosResponse: Decodable {
    let videos: [VideoObject]
    let continuation: String?

    enum CodingKeys: String, CodingKey { case videos, continuation }

    init(videos: [VideoObject] = [], continuation: String? = nil) {
        self.videos = videos; self.continuation = continuation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videos = (try c.decodeIfPresent([VideoObject].self, forKey: .videos)) ?? []
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
    }
}

struct ChannelRelatedResponse: Decodable {
    let relatedChannels: [ChannelObject]
    let continuation: String?

    enum CodingKeys: String, CodingKey { case relatedChannels, continuation }

    init(relatedChannels: [ChannelObject] = [], continuation: String? = nil) {
        self.relatedChannels = relatedChannels; self.continuation = continuation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        relatedChannels = (try c.decodeIfPresent([ChannelObject].self, forKey: .relatedChannels)) ?? []
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
    }
}
