import Foundation

struct Thumbnail: Decodable, Hashable {
    let quality: String
    let url: String
    let width: Int
    let height: Int

    init(quality: String = "", url: String, width: Int = 0, height: Int = 0) {
        self.quality = quality; self.url = url; self.width = width; self.height = height
    }

    enum CodingKeys: String, CodingKey { case quality, url, width, height }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quality = (try c.decodeIfPresent(String.self, forKey: .quality)) ?? ""
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        width = (try c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        height = (try c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
    }

    /// yt-dlp lumps channel banner crops and the avatar into one flat thumbnail list.
    /// Banners are named "banner*" and are wide (~6:1); the avatar is roughly square.
    var isLikelyBanner: Bool {
        if quality.lowercased().contains("banner") { return true }
        if quality.lowercased().contains("avatar") { return false }
        guard width > 0, height > 0 else { return false }
        return Double(width) / Double(height) > 2.5
    }
}

// Invidious instances often embed internal http://host:3000 URLs in JSON responses.
// Upgrade them to HTTPS and strip the internal port so ATS accepts them.
func httpsURL(_ s: String) -> URL? {
    guard !s.isEmpty else { return nil }
    guard s.hasPrefix("http://"), var c = URLComponents(string: s) else { return URL(string: s) }
    c.scheme = "https"
    c.port = nil
    return c.url
}
