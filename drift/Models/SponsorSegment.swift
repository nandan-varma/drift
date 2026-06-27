import Foundation

struct SponsorSegment: Decodable {
    let segment: [Double]
    let category: String

    var start: Double { segment.first ?? 0 }
    var end: Double { segment.count > 1 ? segment[1] : (segment.first ?? 0) }
}
