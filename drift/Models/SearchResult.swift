import Foundation

struct HashtagResult: Decodable {
    let type: String
    let title: String
    let url: String
    let channelCount: Int
    let videoCount: Int

    enum CodingKeys: String, CodingKey {
        case type, title, url, channelCount, videoCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? "hashtag"
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        channelCount = (try c.decodeIfPresent(Int.self, forKey: .channelCount)) ?? 0
        videoCount = (try c.decodeIfPresent(Int.self, forKey: .videoCount)) ?? 0
    }
}

enum SearchResult: Decodable {
    case video(VideoObject)
    case channel(ChannelObject)
    case playlist(PlaylistObject)
    case hashtag(HashtagResult)
    case unknown

    enum CodingKeys: String, CodingKey { case type }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? ""

        switch type {
        case "video":
            self = .video(try VideoObject(from: decoder))
        case "channel":
            self = .channel(try ChannelObject(from: decoder))
        case "playlist":
            self = .playlist(try PlaylistObject(from: decoder))
        case "hashtag":
            self = .hashtag(try HashtagResult(from: decoder))
        default:
            if let v = try? VideoObject(from: decoder), !v.videoId.isEmpty {
                self = .video(v)
            } else {
                self = .unknown
            }
        }
    }
}
