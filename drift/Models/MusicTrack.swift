import Foundation

struct MusicTrack: Decodable, Hashable {
    let song: String
    let artist: String
    let album: String
    let license: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        song    = (try c.decodeIfPresent(String.self, forKey: .song))    ?? ""
        artist  = (try c.decodeIfPresent(String.self, forKey: .artist))  ?? ""
        album   = (try c.decodeIfPresent(String.self, forKey: .album))   ?? ""
        license = (try c.decodeIfPresent(String.self, forKey: .license)) ?? ""
    }

    enum CodingKeys: String, CodingKey { case song, artist, album, license }
}
