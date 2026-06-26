import Foundation

struct Thumbnail: Decodable, Hashable {
    let quality: String  // empty for ImageObject (authorThumbnails — no quality field in API)
    let url: String
    let width: Int
    let height: Int

    init(quality: String = "", url: String, width: Int = 0, height: Int = 0) {
        self.quality = quality; self.url = url; self.width = width; self.height = height
    }

    enum CodingKeys: String, CodingKey { case quality, url, width, height }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quality = (try? c.decodeIfPresent(String.self, forKey: .quality)) ?? ""
        url = (try? c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        width = (try? c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
    }
}

struct Video: Decodable, Identifiable, Hashable {
    let videoId: String
    let title: String
    let author: String
    let authorId: String
    let description: String
    let publishedText: String
    let viewCount: Int
    let likeCount: Int
    let lengthSeconds: Int
    let liveNow: Bool
    let published: Int
    let videoThumbnails: [Thumbnail]
    let authorThumbnails: [Thumbnail]
    let recommendedVideos: [Video]
    let viewCountText: String
    let subCountText: String
    let musicTracks: [MusicTrack]

    var id: String { videoId }

    enum CodingKeys: String, CodingKey {
        case videoId, title, author, authorId, description, publishedText
        case viewCount, viewCountText, likeCount, lengthSeconds, liveNow, published, subCountText
        case videoThumbnails, authorThumbnails, recommendedVideos, musicTracks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // videoId is the primary key — still required so we don't create phantom entries
        videoId      = try c.decode(String.self, forKey: .videoId)
        title        = (try? c.decodeIfPresent(String.self, forKey: .title))    ?? ""
        author       = (try? c.decodeIfPresent(String.self, forKey: .author))   ?? ""
        authorId     = (try? c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        description = (try? c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        publishedText = (try? c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        viewCount = (try? c.decodeIfPresent(Int.self, forKey: .viewCount)) ?? 0
        viewCountText = (try? c.decodeIfPresent(String.self, forKey: .viewCountText)) ?? ""
        likeCount = (try? c.decodeIfPresent(Int.self, forKey: .likeCount)) ?? 0
        lengthSeconds = (try? c.decodeIfPresent(Int.self, forKey: .lengthSeconds)) ?? 0
        liveNow = (try? c.decodeIfPresent(Bool.self, forKey: .liveNow)) ?? false
        published = (try? c.decodeIfPresent(Int.self, forKey: .published)) ?? 0
        subCountText = (try? c.decodeIfPresent(String.self, forKey: .subCountText)) ?? ""
        videoThumbnails = (try? c.decodeIfPresent([Thumbnail].self, forKey: .videoThumbnails)) ?? []
        authorThumbnails = (try? c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        recommendedVideos = (try? c.decodeIfPresent([Video].self, forKey: .recommendedVideos)) ?? []
        musicTracks = (try? c.decodeIfPresent([MusicTrack].self, forKey: .musicTracks)) ?? []
    }

    init(videoId: String, title: String, author: String, authorId: String,
         description: String = "", publishedText: String = "",
         viewCount: Int = 0, viewCountText: String = "", likeCount: Int = 0, lengthSeconds: Int = 0,
         liveNow: Bool = false, published: Int = 0, videoThumbnails: [Thumbnail] = []) {
        self.videoId = videoId; self.title = title; self.author = author; self.authorId = authorId
        self.description = description; self.publishedText = publishedText
        self.viewCount = viewCount; self.viewCountText = viewCountText
        self.likeCount = likeCount; self.lengthSeconds = lengthSeconds
        self.liveNow = liveNow; self.published = published; self.videoThumbnails = videoThumbnails
        self.authorThumbnails = []; self.recommendedVideos = []; self.musicTracks = []
        self.subCountText = ""
    }

    // YouTube CDN thumbnails — bypass Invidious proxy entirely for fast, reliable loading.
    // hqdefault (480×360) always exists; maxresdefault (1280×720) may 404 on older videos.
    var cardThumbnailURL:   URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg")! }
    var hqThumbnailURL:     URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")! }
    var maxresThumbnailURL: URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/maxresdefault.jpg")! }
    var bestThumbnailURL:   URL? { hqThumbnailURL }

    var authorThumbnailURL: URL? {
        authorThumbnails.max(by: { $0.width < $1.width }).flatMap { httpsURL($0.url) }
    }

    func formattedDuration() -> String {
        guard lengthSeconds > 0 else { return "" }
        let h = lengthSeconds / 3600, m = (lengthSeconds % 3600) / 60, s = lengthSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    func formattedViewCount() -> String {
        if !viewCountText.isEmpty { return viewCountText }  // API string (e.g. "1.2M views") — preferred, always present in recommended videos
        if viewCount == 0 { return "" }
        if viewCount < 1_000 { return "\(viewCount) views" }
        if viewCount < 1_000_000 { return String(format: "%.1fK views", Double(viewCount) / 1_000) }
        return String(format: "%.1fM views", Double(viewCount) / 1_000_000)
    }
}

struct MusicTrack: Decodable, Hashable {
    let song: String
    let artist: String
    let album: String
    let license: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        song    = (try? c.decodeIfPresent(String.self, forKey: .song))    ?? ""
        artist  = (try? c.decodeIfPresent(String.self, forKey: .artist))  ?? ""
        album   = (try? c.decodeIfPresent(String.self, forKey: .album))   ?? ""
        license = (try? c.decodeIfPresent(String.self, forKey: .license)) ?? ""
    }

    enum CodingKeys: String, CodingKey { case song, artist, album, license }
}

struct Channel: Decodable, Identifiable {
    let authorId: String
    let author: String
    let subCountText: String
    let description: String
    let authorThumbnails: [Thumbnail]
    let authorBanners: [Thumbnail]
    let latestVideos: [Video]

    var id: String { authorId }

    enum CodingKeys: String, CodingKey {
        case authorId, author, subCountText, description, authorThumbnails, authorBanners, latestVideos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        authorId = try c.decode(String.self, forKey: .authorId)
        author = try c.decode(String.self, forKey: .author)
        subCountText = (try? c.decodeIfPresent(String.self, forKey: .subCountText)) ?? ""
        description = (try? c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        authorThumbnails = (try? c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        authorBanners = (try? c.decodeIfPresent([Thumbnail].self, forKey: .authorBanners)) ?? []
        latestVideos = (try? c.decodeIfPresent([Video].self, forKey: .latestVideos)) ?? []
    }

    var thumbnailURL: URL? { authorThumbnails.max(by: { $0.width < $1.width }).flatMap { httpsURL($0.url) } }
    var bannerURL: URL? { authorBanners.first.flatMap { httpsURL($0.url) } }
}

struct Comment: Decodable, Identifiable {
    let commentId: String
    let content: String
    let author: String
    let authorId: String
    let publishedText: String
    let likeCount: Int
    let authorThumbnails: [Thumbnail]

    var id: String { commentId }

    enum CodingKeys: String, CodingKey {
        case commentId, content, author, authorId, publishedText, likeCount, authorThumbnails
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commentId = try c.decode(String.self, forKey: .commentId)
        content = try c.decode(String.self, forKey: .content)
        author = (try? c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try? c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        publishedText = (try? c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        likeCount = (try? c.decodeIfPresent(Int.self, forKey: .likeCount)) ?? 0
        authorThumbnails = (try? c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
    }

    var avatarURL: URL? { authorThumbnails.last.flatMap { httpsURL($0.url) } }
}

struct CommentsResponse: Decodable {
    let comments: [Comment]
    let commentCount: Int?
    let continuation: String?

    enum CodingKeys: String, CodingKey { case comments, commentCount, continuation }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        comments = (try? c.decodeIfPresent([Comment].self, forKey: .comments)) ?? []
        commentCount = try? c.decodeIfPresent(Int.self, forKey: .commentCount)
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
    }
}

struct SponsorSegment: Decodable {
    let segment: [Double]
    let category: String

    var start: Double { segment.first ?? 0 }
    var end: Double { segment.count > 1 ? segment[1] : (segment.first ?? 0) }
}

// Invidious instances often embed internal http://host:3000 URLs in JSON responses.
// Upgrade them to HTTPS and strip the internal port so ATS accepts them.
private func httpsURL(_ s: String) -> URL? {
    guard !s.isEmpty else { return nil }
    guard s.hasPrefix("http://"), var c = URLComponents(string: s) else { return URL(string: s) }
    c.scheme = "https"
    c.port = nil
    return c.url
}

enum NavDestination: Hashable {
    case video(String)
    case channel(String)
}

enum FeedMode: Equatable {
    case trending
    case popular
    case search(String)
    case subscriptions([String])
    case history
    case watchLater
}
