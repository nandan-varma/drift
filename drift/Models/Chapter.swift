import Foundation

struct Chapter: Identifiable, Decodable {
    let id = UUID()
    let title: String
    let startTime: Double
    let endTime: Double

    enum CodingKeys: String, CodingKey {
        case title, startTime = "start_time", endTime = "end_time"
    }
}
