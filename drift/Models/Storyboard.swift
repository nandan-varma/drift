import Foundation

struct Storyboard: Decodable {
    let url: String
    let templateUrl: String
    let width: Int
    let height: Int
    let count: Int
    let interval: Int
    let storyboardWidth: Int
    let storyboardHeight: Int
    let storyboardCount: Int

    enum CodingKeys: String, CodingKey {
        case url, templateUrl, width, height, count, interval, storyboardWidth, storyboardHeight, storyboardCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = (try c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        templateUrl = (try c.decodeIfPresent(String.self, forKey: .templateUrl)) ?? ""
        width = (try c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        height = (try c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
        count = (try c.decodeIfPresent(Int.self, forKey: .count)) ?? 0
        interval = (try c.decodeIfPresent(Int.self, forKey: .interval)) ?? 0
        storyboardWidth = (try c.decodeIfPresent(Int.self, forKey: .storyboardWidth)) ?? 0
        storyboardHeight = (try c.decodeIfPresent(Int.self, forKey: .storyboardHeight)) ?? 0
        storyboardCount = (try c.decodeIfPresent(Int.self, forKey: .storyboardCount)) ?? 0
    }

    func sheetURL(index: Int) -> URL? {
        URL(string: templateUrl.replacingOccurrences(of: "$M", with: "\(index)"))
    }

    func framePosition(at time: Double) -> (sheet: Int, row: Int, col: Int)? {
        guard interval > 0, count > 0, width > 0 else { return nil }
        let frameIndex = Int(time / Double(interval))
        let sheetIndex = frameIndex / count
        let localIndex = frameIndex % count
        let cols = storyboardWidth / width
        guard cols > 0 else { return nil }
        let row = localIndex / cols
        let col = localIndex % cols
        return (sheetIndex, row, col)
    }
}
