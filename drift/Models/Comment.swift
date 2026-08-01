import Foundation

struct CreatorHeart: Decodable {
    let creatorThumbnail: String
    let creatorName: String

    enum CodingKeys: String, CodingKey { case creatorThumbnail, creatorName }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        creatorThumbnail = (try c.decodeIfPresent(String.self, forKey: .creatorThumbnail)) ?? ""
        creatorName = (try c.decodeIfPresent(String.self, forKey: .creatorName)) ?? ""
    }
}

struct CommentReplies: Decodable {
    let replyCount: Int
    let continuation: String

    enum CodingKeys: String, CodingKey { case replyCount, continuation }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        replyCount = (try c.decodeIfPresent(Int.self, forKey: .replyCount)) ?? 0
        continuation = (try c.decodeIfPresent(String.self, forKey: .continuation)) ?? ""
    }
}

struct Comment: Decodable, Identifiable {
    let commentId: String
    let author: String
    let authorId: String
    let authorUrl: String
    let authorThumbnails: [Thumbnail]
    let authorIsChannelOwner: Bool
    let isEdited: Bool
    let isPinned: Bool
    let isSponsor: Bool?
    let sponsorIconUrl: String?
    let content: String
    let contentHtml: String
    let published: Int64
    let publishedText: String
    let likeCount: Int
    let creatorHeart: CreatorHeart?
    let replies: CommentReplies?

    var id: String { commentId }

    enum CodingKeys: String, CodingKey {
        case commentId, author, authorId, authorUrl, authorThumbnails, authorIsChannelOwner,
             isEdited, isPinned, isSponsor, sponsorIconUrl, content, contentHtml,
             published, publishedText, likeCount, creatorHeart, replies
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commentId = (try c.decodeIfPresent(String.self, forKey: .commentId)) ?? ""
        author = (try c.decodeIfPresent(String.self, forKey: .author)) ?? ""
        authorId = (try c.decodeIfPresent(String.self, forKey: .authorId)) ?? ""
        authorUrl = (try c.decodeIfPresent(String.self, forKey: .authorUrl)) ?? ""
        authorThumbnails = (try c.decodeIfPresent([Thumbnail].self, forKey: .authorThumbnails)) ?? []
        authorIsChannelOwner = (try c.decodeIfPresent(Bool.self, forKey: .authorIsChannelOwner)) ?? false
        isEdited = (try c.decodeIfPresent(Bool.self, forKey: .isEdited)) ?? false
        isPinned = (try c.decodeIfPresent(Bool.self, forKey: .isPinned)) ?? false
        isSponsor = try? c.decodeIfPresent(Bool.self, forKey: .isSponsor)
        sponsorIconUrl = try? c.decodeIfPresent(String.self, forKey: .sponsorIconUrl)
        content = (try c.decodeIfPresent(String.self, forKey: .content)) ?? ""
        contentHtml = (try c.decodeIfPresent(String.self, forKey: .contentHtml)) ?? ""
        published = (try c.decodeIfPresent(Int64.self, forKey: .published)) ?? 0
        publishedText = (try c.decodeIfPresent(String.self, forKey: .publishedText)) ?? ""
        likeCount = (try c.decodeIfPresent(Int.self, forKey: .likeCount)) ?? 0
        creatorHeart = try? c.decodeIfPresent(CreatorHeart.self, forKey: .creatorHeart)
        replies = try? c.decodeIfPresent(CommentReplies.self, forKey: .replies)
    }

    var avatarURL: URL? { authorThumbnails.last.flatMap { httpsURL($0.url) } }

    init(ytDlp json: [String: Any]) {
        commentId = json["id"] as? String ?? ""
        author = json["author"] as? String ?? ""
        authorId = json["author_id"] as? String ?? ""
        authorUrl = json["author_url"] as? String ?? ""
        if let thumb = json["author_thumbnail"] as? String, !thumb.isEmpty {
            authorThumbnails = [Thumbnail(url: thumb)]
        } else {
            authorThumbnails = []
        }
        authorIsChannelOwner = json["author_is_uploader"] as? Bool ?? false
        isEdited = false
        isPinned = json["is_pinned"] as? Bool ?? false
        isSponsor = nil; sponsorIconUrl = nil
        content = json["text"] as? String ?? ""
        contentHtml = content
        if let ts = json["timestamp"] as? Double {
            published = Int64(ts)
        } else if let ts = json["timestamp"] as? Int {
            published = Int64(ts)
        } else {
            published = 0
        }
        publishedText = json["_time_text"] as? String ?? ""
        likeCount = json["like_count"] as? Int ?? 0
        creatorHeart = nil; replies = nil
    }
}

struct CommentsResponse: Decodable {
    let comments: [Comment]
    let commentCount: Int?
    let continuation: String?
    let videoId: String?

    enum CodingKeys: String, CodingKey { case comments, commentCount, continuation, videoId }

    init(comments: [Comment] = [], commentCount: Int? = nil, continuation: String? = nil, videoId: String? = nil) {
        self.comments = comments; self.commentCount = commentCount
        self.continuation = continuation; self.videoId = videoId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        comments = (try c.decodeIfPresent([Comment].self, forKey: .comments)) ?? []
        commentCount = try? c.decodeIfPresent(Int.self, forKey: .commentCount)
        continuation = try? c.decodeIfPresent(String.self, forKey: .continuation)
        videoId = try? c.decodeIfPresent(String.self, forKey: .videoId)
    }
}
