import AVFoundation
import Foundation

enum SponsorBlock {
    static func fetch(videoId: String) async -> [SponsorSegment] {
        let s = AppSettings.shared
        guard s.sponsorBlockEnabled, !s.sponsorBlockCategories.isEmpty else { return [] }
        let catJSON = "[\(s.sponsorBlockCategories.map { "\"\($0)\"" }.joined(separator: ","))]"
        guard var comps = URLComponents(string: "https://sponsor.ajay.app/api/skipSegments") else { return [] }
        comps.queryItems = [URLQueryItem(name: "videoID", value: videoId),
                            URLQueryItem(name: "categories", value: catJSON)]
        guard let url = comps.url else { return [] }
        guard let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        return (try? JSONDecoder().decode([SponsorSegment].self, from: data)) ?? []
    }

    static func wire(on player: AVPlayer, segments: [SponsorSegment]) -> Any {
        let times = segments.map { NSValue(time: CMTime(seconds: $0.start, preferredTimescale: 600)) }
        var skipping = false
        return player.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak player] in
            guard let player, !skipping else { return }
            let now = player.currentTime().seconds
            if let seg = segments.first(where: { now >= $0.start && now < $0.end }) {
                skipping = true
                player.seek(to: CMTime(seconds: seg.end, preferredTimescale: 600)) { finished in
                    skipping = false
                    if !finished { player.seek(to: CMTime(seconds: seg.end, preferredTimescale: 600)) }
                }
            }
        }
    }
}
