import Foundation

struct PlaylistVideo: Decodable, Identifiable {
    let title: String
    let videoId: String
    let author: String
    let authorId: String
    let authorUrl: String
    let videoThumbnails: [Thumbnail]
    let index: Int
    let lengthSeconds: Int

    var id: String { videoId }

    enum CodingKeys: String, CodingKey {
        case title, videoId, author, authorId, authorUrl, videoThumbnails, index, lengthSeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        videoId = (try c.decodeIfPresent(String.self, forKey: .videoId)) ?? ""
        author = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorUrl = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        videoThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .videoThumbnails)) ?? []
        index = (try c.decodeIfPresent(Int.self, forKey: .index)) ?? 0
        lengthSeconds = (try c.decodeIfPresent(Int.self, forKey: .lengthSeconds)) ?? 0
    }
}

struct PlaylistObject: Decodable, Identifiable {
    let type: String
    let title: String
    let playlistId: String
    let playlistThumbnail: String
    let author: String
    let authorId: String
    let authorUrl: String
    let authorVerified: Bool
    let videoCount: Int
    let videos: [PlaylistVideo]

    var id: String { playlistId }

    enum CodingKeys: String, CodingKey {
        case type, title, playlistId, playlistThumbnail, author, authorId, authorUrl, authorVerified, videoCount, videos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? "playlist"
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        playlistId = (try c.decodeIfPresent(String.self, forKey: .playlistId)) ?? ""
        playlistThumbnail = (try c.decodeIfPresent(String.self, forKey: .playlistThumbnail)) ?? ""
        author = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorUrl = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        authorVerified = (try c.decodeIfPresent(Bool.self, forKey: .authorVerified)) ?? false
        videoCount = (try c.decodeIfPresent(Int.self, forKey: .videoCount)) ?? 0
        videos = (try c.decodeIfPresent([PlaylistVideo].self, forKey: .videos)) ?? []
    }
}

struct PlaylistDetail: Decodable, Identifiable {
    let title: String
    let playlistId: String
    let author: String
    let authorId: String
    let authorThumbnails: [Thumbnail]
    let description: String
    let descriptionHtml: String
    let videoCount: Int
    let viewCount: Int64
    let viewCountText: String
    let updated: Int64
    let videos: [PlaylistVideo]

    var id: String { playlistId }

    enum CodingKeys: String, CodingKey {
        case title, playlistId, author, authorId, authorThumbnails, description, descriptionHtml,
             videoCount, viewCount, viewCountText, updated, videos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        playlistId = (try c.decodeIfPresent(String.self, forKey: .playlistId)) ?? ""
        author = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        description = (try c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        descriptionHtml = (try c.decodeIfPresent(String.self, forKey: .descriptionHtml)) ?? ""
        videoCount = (try c.decodeIfPresent(Int.self, forKey: .videoCount)) ?? 0
        viewCount = (try c.decodeIfPresent(Int64.self, forKey: .viewCount)) ?? 0
        viewCountText = (try c.decodeIfPresent(String.self, forKey: .viewCountText)) ?? ""
        updated = (try c.decodeIfPresent(Int64.self, forKey: .updated)) ?? 0
        videos = (try c.decodeIfPresent([PlaylistVideo].self, forKey: .videos)) ?? []
    }
}

struct ChannelPlaylistsResponse: Decodable {
    let playlists: [PlaylistObject]
    let continuation: String?

    enum CodingKeys: String, CodingKey { case playlists, continuation }

    init(playlists: [PlaylistObject] = [], continuation: String? = nil) {
        self.playlists = playlists; self.continuation = continuation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playlists = (try c.decodeIfPresent([PlaylistObject].self, forKey: .playlists)) ?? []
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
    }
}
