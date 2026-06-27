import Foundation

struct CommunityImage: Decodable {
    let imageThumbnails: [Thumbnail]
}

struct CommunityPoll: Decodable {
    let totalVotes: Int
    let choices: [CommunityPollChoice]
}

struct CommunityPollChoice: Decodable {
    let text: String
    let image: [Thumbnail]?

    enum CodingKeys: String, CodingKey { case text, image }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = (try c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        image = try? c.decodeIfPresent([Thumbnail].self, forKey: .image)
    }
}

enum CommunityAttachment {
    case image(CommunityImage)
    case multiImage([[Thumbnail]])
    case video(VideoObject)
    case poll(CommunityPoll)
    case playlist(PlaylistObject)
    case unknown(String)
}

extension CommunityAttachment: Decodable {
    enum CodingKeys: String, CodingKey { case type, error, imageThumbnails, images, totalVotes, choices }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? ""

        switch type {
        case "image":
            let img = try CommunityImage(from: decoder)
            self = .image(img)
        case "multiImage":
            let images = (try c.decodeIfPresent([[Thumbnail]].self, forKey: .images)) ?? []
            self = .multiImage(images)
        case "video":
            let video = try VideoObject(from: decoder)
            self = .video(video)
        case "poll":
            let poll = try CommunityPoll(from: decoder)
            self = .poll(poll)
        case "playlist":
            let playlist = try PlaylistObject(from: decoder)
            self = .playlist(playlist)
        default:
            let err = (try c.decodeIfPresent(String.self, forKey: .error)) ?? "unknown type"
            self = .unknown(err)
        }
    }
}

struct CommunityPostComment: Decodable, Identifiable {
    let commentId: String
    let author: String
    let authorId: String
    let authorThumbnails: [Thumbnail]
    let authorUrl: String
    let authorIsChannelOwner: Bool
    let content: String
    let contentHtml: String
    let published: Int64
    let publishedText: String
    let likeCount: Int
    let isEdited: Bool
    let attachment: CommunityAttachment?

    var id: String { commentId }

    enum CodingKeys: String, CodingKey {
        case commentId, author, authorId, authorThumbnails, authorUrl, authorIsChannelOwner,
             content, contentHtml, published, publishedText, likeCount, isEdited, attachment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commentId = (try c.decodeIfPresent(String.self, forKey: .commentId)) ?? ""
        author = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        authorUrl = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        authorIsChannelOwner = (try c.decodeIfPresent(Bool.self, forKey: .authorIsChannelOwner)) ?? false
        content = (try c.decodeIfPresent(String.self, forKey: .content)) ?? ""
        contentHtml = (try c.decodeIfPresent(String.self, forKey: .contentHtml)) ?? ""
        published = (try c.decodeIfPresent(Int64.self, forKey: .published)) ?? 0
        publishedText = (try c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        likeCount = (try c.decodeIfPresent(Int.self, forKey: .likeCount)) ?? 0
        isEdited = (try c.decodeIfPresent(Bool.self, forKey: .isEdited)) ?? false
        attachment = try? c.decodeIfPresent(CommunityAttachment.self, forKey: .attachment)
    }
}

struct CommunityResponse: Decodable {
    let authorId: String?
    let comments: [CommunityPostComment]
    let continuation: String?

    enum CodingKeys: String, CodingKey { case authorId, comments, continuation }

    init(authorId: String? = nil, comments: [CommunityPostComment] = [], continuation: String? = nil) {
        self.authorId = authorId; self.comments = comments; self.continuation = continuation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        authorId = try? c.decodeIfPresent(String.self, forKey: .authorId)
        comments = (try c.decodeIfPresent([CommunityPostComment].self, forKey: .comments)) ?? []
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
    }
}
