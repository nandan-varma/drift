import Foundation

struct Mix: Decodable {
    let title: String
    let mixId: String
    let videos: [PlaylistVideo]

    enum CodingKeys: String, CodingKey { case title, mixId, videos }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        mixId = (try c.decodeIfPresent(String.self, forKey: .mixId)) ?? ""
        videos = (try c.decodeIfPresent([PlaylistVideo].self, forKey: .videos)) ?? []
    }
}
