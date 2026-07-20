import Foundation

// MARK: - VideoObject (common across list endpoints)

struct VideoObject: Decodable, Identifiable, Hashable {
    let videoId: String
    let title: String
    let author: String
    let authorId: String
    let authorUrl: String
    let authorVerified: Bool
    let videoThumbnails: [Thumbnail]
    let authorThumbnails: [Thumbnail]
    let description: String
    let descriptionHtml: String
    let viewCount: Int64
    let viewCountText: String
    let lengthSeconds: Int
    let published: Int64
    let publishedText: String
    let liveNow: Bool
    let premium: Bool
    let paid: Bool
    let isUpcoming: Bool
    let premiereTimestamp: Int64?
    let hasCaptions: Bool
    let isNew: Bool

    var id: String { videoId }

    enum CodingKeys: String, CodingKey {
        case videoId, title, author, authorId, authorUrl, authorVerified, videoThumbnails,
             authorThumbnails, description, descriptionHtml, viewCount, viewCountText,
             lengthSeconds, published, publishedText, liveNow, premium, paid,
             isUpcoming, premiereTimestamp, hasCaptions, isNew
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videoId        = (try c.decodeIfPresent(String.self, forKey: .videoId)) ?? ""
        title          = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        author         = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId       = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorUrl      = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        authorVerified = (try c.decodeIfPresent(Bool.self, forKey: .authorVerified)) ?? false
        videoThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .videoThumbnails)) ?? []
        authorThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        description    = (try c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        descriptionHtml = (try c.decodeIfPresent(String.self, forKey: .descriptionHtml)) ?? ""
        viewCount      = (try c.decodeIfPresent(Int64.self, forKey: .viewCount)) ?? 0
        viewCountText  = (try c.decodeIfPresent(String.self, forKey: .viewCountText)) ?? ""
        lengthSeconds  = (try c.decodeIfPresent(Int.self, forKey: .lengthSeconds)) ?? 0
        published      = (try c.decodeIfPresent(Int64.self, forKey: .published)) ?? 0
        publishedText  = (try c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        liveNow        = (try c.decodeIfPresent(Bool.self, forKey: .liveNow)) ?? false
        premium        = (try c.decodeIfPresent(Bool.self, forKey: .premium)) ?? false
        paid           = (try c.decodeIfPresent(Bool.self, forKey: .paid)) ?? false
        isUpcoming     = (try c.decodeIfPresent(Bool.self, forKey: .isUpcoming)) ?? false
        premiereTimestamp = try? c.decodeIfPresent(Int64.self, forKey: .premiereTimestamp)
        hasCaptions    = (try c.decodeIfPresent(Bool.self, forKey: .hasCaptions)) ?? false
        isNew          = (try c.decodeIfPresent(Bool.self, forKey: .isNew)) ?? false
    }

    // Convenience initializer for manual construction (e.g. WatchEntry.asVideo)
    init(videoId: String, title: String = "", author: String = "", authorId: String = "",
         authorUrl: String = "", authorVerified: Bool = false,
         videoThumbnails: [Thumbnail] = [], authorThumbnails: [Thumbnail] = [],
         description: String = "", descriptionHtml: String = "",
         viewCount: Int64 = 0, viewCountText: String = "", lengthSeconds: Int = 0,
         published: Int64 = 0, publishedText: String = "",
         liveNow: Bool = false, premium: Bool = false, paid: Bool = false,
         isUpcoming: Bool = false, premiereTimestamp: Int64? = nil,
         hasCaptions: Bool = false, isNew: Bool = false) {
        self.videoId = videoId; self.title = title; self.author = author; self.authorId = authorId
        self.authorUrl = authorUrl; self.authorVerified = authorVerified
        self.videoThumbnails = videoThumbnails; self.authorThumbnails = authorThumbnails
        self.description = description; self.descriptionHtml = descriptionHtml
        self.viewCount = viewCount; self.viewCountText = viewCountText
        self.lengthSeconds = lengthSeconds; self.published = published; self.publishedText = publishedText
        self.liveNow = liveNow; self.premium = premium; self.paid = paid
        self.isUpcoming = isUpcoming; self.premiereTimestamp = premiereTimestamp
        self.hasCaptions = hasCaptions; self.isNew = isNew
    }
}

// MARK: - Video sub-types

struct Storyboard: Decodable {
    let url: String
    let templateUrl: String
    let width: Int
    let height: Int
    let count: Int
    let interval: Int
    let storyboardWidth: Int
    let storyboardHeight: Int
    let storyboardCount: Int

    enum CodingKeys: String, CodingKey {
        case url, templateUrl, width, height, count, interval, storyboardWidth, storyboardHeight, storyboardCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        templateUrl = (try c.decodeIfPresent(String.self, forKey: .templateUrl)) ?? ""
        width = (try c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        height = (try c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
        count = (try c.decodeIfPresent(Int.self, forKey: .count)) ?? 0
        interval = (try c.decodeIfPresent(Int.self, forKey: .interval)) ?? 0
        storyboardWidth = (try c.decodeIfPresent(Int.self, forKey: .storyboardWidth)) ?? 0
        storyboardHeight = (try c.decodeIfPresent(Int.self, forKey: .storyboardHeight)) ?? 0
        storyboardCount = (try c.decodeIfPresent(Int.self, forKey: .storyboardCount)) ?? 0
    }
}

struct AdaptiveFormat: Decodable {
    let index: String?
    let bitrate: String?
    let initial: String?
    let url: String
    let itag: String
    let type: String
    let clen: String?
    let lmt: String?
    let projectionType: String?
    let container: String?
    let encoding: String?
    let qualityLabel: String?
    let resolution: String?
    let fps: Int?
    let audioQuality: String?
    let audioSampleRate: String?
    let audioChannels: Int?

    enum CodingKeys: String, CodingKey {
        case index, bitrate, initial = "init", url, itag, type, clen, lmt, projectionType,
             container, encoding, qualityLabel, resolution, fps, audioQuality, audioSampleRate, audioChannels
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        index = try? c.decodeIfPresent(String.self, forKey: .index)
        bitrate = try? c.decodeIfPresent(String.self, forKey: .bitrate)
        initial = try? c.decodeIfPresent(String.self, forKey: .initial)
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        itag = (try c.decodeIfPresent(String.self, forKey: .itag)) ?? ""
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? ""
        clen = try? c.decodeIfPresent(String.self, forKey: .clen)
        lmt = try? c.decodeIfPresent(String.self, forKey: .lmt)
        projectionType = try? c.decodeIfPresent(String.self, forKey: .projectionType)
        container = try? c.decodeIfPresent(String.self, forKey: .container)
        encoding = try? c.decodeIfPresent(String.self, forKey: .encoding)
        qualityLabel = try? c.decodeIfPresent(String.self, forKey: .qualityLabel)
        resolution = try? c.decodeIfPresent(String.self, forKey: .resolution)
        fps = try? c.decodeIfPresent(Int.self, forKey: .fps)
        audioQuality = try? c.decodeIfPresent(String.self, forKey: .audioQuality)
        audioSampleRate = try? c.decodeIfPresent(String.self, forKey: .audioSampleRate)
        audioChannels = try? c.decodeIfPresent(Int.self, forKey: .audioChannels)
    }
}

struct FormatStream: Decodable {
    let url: String
    let itag: String
    let type: String
    let quality: String
    let bitrate: String?
    let container: String
    let encoding: String
    let qualityLabel: String
    let resolution: String
    let size: String

    enum CodingKeys: String, CodingKey {
        case url, itag, type, quality, bitrate, container, encoding, qualityLabel, resolution, size
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        itag = (try c.decodeIfPresent(String.self, forKey: .itag)) ?? ""
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? ""
        quality = (try c.decodeIfPresent(String.self, forKey: .quality)) ?? ""
        bitrate = try? c.decodeIfPresent(String.self, forKey: .bitrate)
        container = (try c.decodeIfPresent(String.self, forKey: .container)) ?? ""
        encoding = (try c.decodeIfPresent(String.self, forKey: .encoding)) ?? ""
        qualityLabel = (try c.decodeIfPresent(String.self, forKey: .qualityLabel)) ?? ""
        resolution = (try c.decodeIfPresent(String.self, forKey: .resolution)) ?? ""
        size = (try c.decodeIfPresent(String.self, forKey: .size)) ?? ""
    }
}

// MARK: - VideoDetail (full /api/v1/videos/:id response)

struct VideoDetail: Decodable, Identifiable {
    let videoId: String
    let title: String
    let author: String
    let authorId: String
    let authorUrl: String
    let authorVerified: Bool
    let videoThumbnails: [Thumbnail]
    let authorThumbnails: [Thumbnail]
    let storyboards: [Storyboard]
    let description: String
    let descriptionHtml: String
    let published: Int64
    let publishedText: String
    let keywords: [String]
    let viewCount: Int64
    let likeCount: Int
    let dislikeCount: Int
    let paid: Bool
    let premium: Bool
    let isFamilyFriendly: Bool
    let allowedRegions: [String]
    let genre: String
    let genreUrl: String
    let subCountText: String
    let lengthSeconds: Int
    let allowRatings: Bool
    let rating: Double
    let isListed: Bool
    let liveNow: Bool
    let isPostLiveDvr: Bool
    let isUpcoming: Bool
    let dashUrl: String
    let premiereTimestamp: Int64?
    let hlsUrl: String?
    let adaptiveFormats: [AdaptiveFormat]
    let formatStreams: [FormatStream]
    let captions: [Caption]
    let musicTracks: [MusicTrack]
    let recommendedVideos: [VideoObject]

    var id: String { videoId }

    enum CodingKeys: String, CodingKey {
        case videoId, title, author, authorId, authorUrl, authorVerified, videoThumbnails,
             authorThumbnails, storyboards, description, descriptionHtml, published, publishedText,
             keywords, viewCount, likeCount, dislikeCount, paid, premium, isFamilyFriendly,
             allowedRegions, genre, genreUrl, subCountText, lengthSeconds, allowRatings, rating,
             isListed, liveNow, isPostLiveDvr, isUpcoming, dashUrl, premiereTimestamp, hlsUrl,
             adaptiveFormats, formatStreams, captions, musicTracks, recommendedVideos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videoId        = (try c.decodeIfPresent(String.self, forKey: .videoId)) ?? ""
        title          = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        author         = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId       = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorUrl      = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        authorVerified = (try c.decodeIfPresent(Bool.self, forKey: .authorVerified)) ?? false
        videoThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .videoThumbnails)) ?? []
        authorThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        storyboards    = (try c.decodeIfPresent([Storyboard].self, forKey: .storyboards)) ?? []
        description    = (try c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        descriptionHtml = (try c.decodeIfPresent(String.self, forKey: .descriptionHtml)) ?? ""
        published      = (try c.decodeIfPresent(Int64.self, forKey: .published)) ?? 0
        publishedText  = (try c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        keywords       = (try c.decodeIfPresent([String].self, forKey: .keywords)) ?? []
        viewCount      = (try c.decodeIfPresent(Int64.self, forKey: .viewCount)) ?? 0
        likeCount      = (try c.decodeIfPresent(Int.self, forKey: .likeCount)) ?? 0
        dislikeCount   = (try c.decodeIfPresent(Int.self, forKey: .dislikeCount)) ?? 0
        paid           = (try c.decodeIfPresent(Bool.self, forKey: .paid)) ?? false
        premium        = (try c.decodeIfPresent(Bool.self, forKey: .premium)) ?? false
        isFamilyFriendly = (try c.decodeIfPresent(Bool.self, forKey: .isFamilyFriendly)) ?? false
        allowedRegions = (try c.decodeIfPresent([String].self, forKey: .allowedRegions)) ?? []
        genre          = (try c.decodeIfPresent(String.self, forKey: .genre)) ?? ""
        genreUrl       = (try c.decodeIfPresent(String.self, forKey: .genreUrl)) ?? ""
        subCountText   = (try c.decodeIfPresent(String.self, forKey: .subCountText)) ?? ""
        lengthSeconds  = (try c.decodeIfPresent(Int.self, forKey: .lengthSeconds)) ?? 0
        allowRatings   = (try c.decodeIfPresent(Bool.self, forKey: .allowRatings)) ?? false
        rating         = (try c.decodeIfPresent(Double.self, forKey: .rating)) ?? 0.0
        isListed       = (try c.decodeIfPresent(Bool.self, forKey: .isListed)) ?? false
        liveNow        = (try c.decodeIfPresent(Bool.self, forKey: .liveNow)) ?? false
        isPostLiveDvr  = (try c.decodeIfPresent(Bool.self, forKey: .isPostLiveDvr)) ?? false
        isUpcoming     = (try c.decodeIfPresent(Bool.self, forKey: .isUpcoming)) ?? false
        dashUrl        = (try c.decodeIfPresent(String.self, forKey: .dashUrl)) ?? ""
        premiereTimestamp = try? c.decodeIfPresent(Int64.self, forKey: .premiereTimestamp)
        hlsUrl         = try? c.decodeIfPresent(String.self, forKey: .hlsUrl)
        adaptiveFormats = (try c.decodeIfPresent([AdaptiveFormat].self, forKey: .adaptiveFormats)) ?? []
        formatStreams  = (try c.decodeIfPresent([FormatStream].self, forKey: .formatStreams)) ?? []
        captions       = (try c.decodeIfPresent([Caption].self, forKey: .captions)) ?? []
        musicTracks    = (try c.decodeIfPresent([MusicTrack].self, forKey: .musicTracks)) ?? []
        recommendedVideos = (try c.decodeIfPresent([VideoObject].self, forKey: .recommendedVideos)) ?? []
    }
}

// MARK: - Shared video formatting

protocol VideoFormatting {
    var lengthSeconds: Int { get }
    var viewCount: Int64 { get }
    var viewCountText: String { get }
}

extension VideoFormatting {
    // Default for types (VideoDetail) that have no viewCountText field.
    var viewCountText: String { "" }

    func formattedDuration() -> String {
        guard lengthSeconds > 0 else { return "" }
        let h = lengthSeconds / 3600, m = (lengthSeconds % 3600) / 60, s = lengthSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    func formattedViewCount() -> String {
        if !viewCountText.isEmpty { return viewCountText }
        if viewCount == 0 { return "" }
        return "\(formatCount(Int(viewCount))) views"
    }
}

extension VideoObject: VideoFormatting {}
extension VideoDetail: VideoFormatting {}

// MARK: - VideoObject helpers

extension VideoObject {
    // YouTube CDN thumbnails — bypass Invidious proxy entirely for fast, reliable loading.
    var cardThumbnailURL:   URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg")! }
    var hqThumbnailURL:     URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")! }
    var maxresThumbnailURL: URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/maxresdefault.jpg")! }
    var bestThumbnailURL:   URL? { hqThumbnailURL }

    var authorThumbnailURL: URL? {
        authorThumbnails.max(by: { $0.width < $1.width }).flatMap { httpsURL($0.url) }
    }
}

// MARK: - VideoDetail -> VideoObject conversion

extension VideoDetail {
    var asVideoObject: VideoObject {
        VideoObject(
            videoId: videoId, title: title, author: author, authorId: authorId,
            authorUrl: authorUrl, authorVerified: authorVerified,
            videoThumbnails: videoThumbnails, authorThumbnails: authorThumbnails,
            description: description, descriptionHtml: descriptionHtml,
            viewCount: viewCount, viewCountText: "",
            lengthSeconds: lengthSeconds, published: published,
            publishedText: publishedText,
            liveNow: liveNow, premium: premium, paid: paid,
            isUpcoming: isUpcoming, premiereTimestamp: premiereTimestamp,
            hasCaptions: !captions.isEmpty, isNew: false
        )
    }
}

// MARK: - Storyboard helpers

extension Storyboard {
    func sheetURL(index: Int) -> URL? {
        URL(string: templateUrl.replacingOccurrences(of: "$M", with: "\(index)"))
    }

    func framePosition(at time: Double) -> (sheet: Int, row: Int, col: Int)? {
        guard interval > 0, count > 0 else { return nil }
        let frameIndex = Int(time / Double(interval))
        let sheetIndex = frameIndex / count
        let localIndex = frameIndex % count
        let cols = storyboardWidth / width
        guard cols > 0 else { return nil }
        let row = localIndex / cols
        let col = localIndex % cols
        return (sheetIndex, row, col)
    }
}

// MARK: - AdaptiveFormat helpers

extension AdaptiveFormat {
    var qualityLabelGroup: String {
        if let ql = qualityLabel, !ql.isEmpty { return ql }
        if let res = resolution, !res.isEmpty { return res }
        return "Unknown"
    }
}

// MARK: - yt-dlp format initializers

extension FormatStream {
    init(from entry: [String: Any]) {
        let ext = entry["ext"] as? String ?? ""
        let vcodec = entry["vcodec"] as? String ?? ""
        let acodec = entry["acodec"] as? String ?? ""
        let w = entry["width"] as? Int ?? 0
        let h = entry["height"] as? Int ?? 0

        url = entry["url"] as? String ?? ""
        itag = entry["format_id"] as? String ?? ""
        type = "video/\(ext); codecs=\"\(vcodec), \(acodec)\""
        quality = entry["format_note"] as? String ?? "\(h)p"
        if let tbr = entry["tbr"] as? Double { bitrate = String(Int(tbr)) }
        else if let tbr = entry["tbr"] as? Int { bitrate = String(tbr) }
        else { bitrate = nil }
        container = ext
        encoding = vcodec
        qualityLabel = entry["format_note"] as? String ?? "\(h)p"
        resolution = w > 0 && h > 0 ? "\(w)x\(h)" : (entry["resolution"] as? String ?? "")
        size = w > 0 && h > 0 ? "\(w)x\(h)" : ""
    }
}

extension AdaptiveFormat {
    init(from entry: [String: Any]) {
        let ext = entry["ext"] as? String ?? ""
        let vcodec = entry["vcodec"] as? String ?? "none"
        let acodec = entry["acodec"] as? String ?? "none"
        let isVideo = vcodec != "none"
        let codec = isVideo ? vcodec : acodec
        let w = entry["width"] as? Int ?? 0
        let h = entry["height"] as? Int ?? 0

        url = entry["url"] as? String ?? ""
        itag = entry["format_id"] as? String ?? ""
        type = isVideo ? "video/\(ext); codecs=\"\(codec)\"" : "audio/\(ext); codecs=\"\(codec)\""
        if let fs = entry["filesize"] as? Int { clen = String(fs) }
        else if let fs = entry["filesize"] as? Double { clen = String(Int(fs)) }
        else { clen = nil }
        container = ext
        encoding = codec
        qualityLabel = entry["format_note"] as? String ?? (isVideo ? "\(h)p" : "")
        resolution = w > 0 && h > 0 ? "\(w)x\(h)" : (entry["resolution"] as? String ?? "")
        fps = entry["fps"] as? Int
        if let asr = entry["asr"] as? Int { audioSampleRate = String(asr) }
        else { audioSampleRate = nil }
        audioChannels = entry["audio_channels"] as? Int
        let qnote = entry["format_note"] as? String ?? ""
        audioQuality = isVideo ? nil : (qnote.isEmpty ? nil : "AUDIO_QUALITY_\(qnote.uppercased())")
        if let tbr = entry["tbr"] as? Double { bitrate = String(Int(tbr)) }
        else if let tbr = entry["tbr"] as? Int { bitrate = String(tbr) }
        else { bitrate = nil }
        index = nil
        initial = nil
        lmt = nil
        projectionType = nil
    }
}

// MARK: - VideoDetail helpers

extension VideoDetail {
    var cardThumbnailURL:   URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg")! }
    var hqThumbnailURL:     URL { URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")! }
    var bestThumbnailURL:   URL? { hqThumbnailURL }

    var authorThumbnailURL: URL? {
        authorThumbnails.max(by: { $0.width < $1.width }).flatMap { httpsURL($0.url) }
    }
}

// MARK: - yt-dlp JSON fallback initializer

extension VideoDetail {
    init(from json: [String: Any], videoId: String) {
        let fmtCount: (Any?) -> Int = { ($0 as? Int) ?? Int(($0 as? String) ?? "") ?? 0 }

        self.videoId = videoId
        title = json["title"] as? String ?? ""
        author = (json["channel"] as? String) ?? (json["uploader"] as? String) ?? ""
        authorId = (json["channel_id"] as? String) ?? (json["uploader_id"] as? String) ?? ""
        authorUrl = (json["channel_url"] as? String) ?? ""
        authorVerified = json["channel_is_verified"] as? Bool ?? false
        videoThumbnails = (json["thumbnails"] as? [[String: Any]])?.compactMap { dict in
            guard let url = dict["url"] as? String else { return nil }
            let w = dict["width"] as? Int ?? 0
            let h = dict["height"] as? Int ?? 0
            return Thumbnail(quality: dict["id"] as? String ?? "", url: url, width: w, height: h)
        } ?? [Thumbnail(quality: "maxres", url: json["thumbnail"] as? String ?? "", width: 1280, height: 720)]
        authorThumbnails = []

        storyboards = []
        description = json["description"] as? String ?? ""
        descriptionHtml = description

        let uploadDate = json["upload_date"] as? String ?? ""
        if let ts = json["timestamp"] as? Int {
            published = Int64(ts)
        } else if uploadDate.count == 8 {
            let df = DateFormatter(); df.dateFormat = "yyyyMMdd"
            published = Int64(df.date(from: uploadDate)?.timeIntervalSince1970 ?? 0)
        } else {
            published = 0
        }
        publishedText = {
            if uploadDate.count == 8 {
                let y = uploadDate.prefix(4); let m = uploadDate.dropFirst(4).prefix(2); let d = uploadDate.suffix(2)
                return "\(y)-\(m)-\(d)"
            }
            return ""
        }()

        keywords = json["tags"] as? [String] ?? []
        viewCount = Int64(json["view_count"] as? Int ?? 0)
        likeCount = json["like_count"] as? Int ?? 0
        dislikeCount = 0
        paid = false
        premium = false
        isFamilyFriendly = false
        allowedRegions = []
        genre = (json["categories"] as? [String])?.first ?? ""
        genreUrl = ""
        let followerCount = json["channel_follower_count"] as? Int ?? 0
        subCountText = followerCount > 0 ? formatSubCount(followerCount) : ""
        lengthSeconds = json["duration"] as? Int ?? 0
        allowRatings = true
        rating = 0.0
        isListed = json["availability"] as? String == "public"
        liveNow = json["is_live"] as? Bool ?? false
        isPostLiveDvr = json["was_live"] as? Bool ?? false
        isUpcoming = json["availability"] as? String == "upcoming"
        dashUrl = ""
        premiereTimestamp = nil
        hlsUrl = json["manifest_url"] as? String

        let allFormats = json["formats"] as? [[String: Any]] ?? []
        var adaptive: [AdaptiveFormat] = []
        var combined: [FormatStream] = []
        for entry in allFormats {
            let vcodec = entry["vcodec"] as? String ?? "none"
            let acodec = entry["acodec"] as? String ?? "none"
            let hasVideo = vcodec != "none"
            let hasAudio = acodec != "none"
            if hasVideo, hasAudio {
                combined.append(FormatStream(from: entry))
            } else if hasVideo || hasAudio {
                adaptive.append(AdaptiveFormat(from: entry))
            }
        }
        adaptiveFormats = adaptive
        formatStreams = combined

        captions = Self.parseCaptions(from: json)
        musicTracks = []
        recommendedVideos = []
    }

    private static func parseCaptions(from json: [String: Any]) -> [Caption] {
        var result: [Caption] = []
        if let subs = json["subtitles"] as? [String: Any] {
            for (lang, entries) in subs {
                guard let entries = entries as? [[String: Any]], let first = entries.first else { continue }
                let name = first["name"] as? String
                let vttUrl = entries.first(where: { ($0["ext"] as? String) == "vtt" })?["url"] as? String
                let label = name ?? Locale.current.localizedString(forLanguageCode: lang) ?? lang
                result.append(Caption(label: label, languageCode: lang, url: vttUrl))
            }
        }
        if let auto = json["automatic_captions"] as? [String: Any] {
            for (lang, entries) in auto {
                guard !result.contains(where: { $0.languageCode == lang }) else { continue }
                guard let entries = entries as? [[String: Any]], let first = entries.first else { continue }
                let name = first["name"] as? String
                let vttUrl = entries.first(where: { ($0["ext"] as? String) == "vtt" })?["url"] as? String
                let label = name ?? Locale.current.localizedString(forLanguageCode: lang) ?? lang
                result.append(Caption(label: label, languageCode: lang, url: vttUrl))
            }
        }
        return result
    }
}

private func formatSubCount(_ count: Int) -> String {
    count > 0 ? "\(formatCount(count)) subscribers" : ""
}
