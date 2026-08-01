import Foundation

struct Chapter: Identifiable, Decodable {
    let id = UUID()
    let title: String
    let startTime: Double
    let endTime: Double

    enum CodingKeys: String, CodingKey {
        case title, startTime = "start_time", endTime = "end_time"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        startTime = (try c.decodeIfPresent(Double.self, forKey: .startTime)) ?? 0
        endTime = (try c.decodeIfPresent(Double.self, forKey: .endTime)) ?? 0
    }
}
