import Foundation
import Testing

@testable import drift

struct StoryboardTests {

    private func makeStoryboard(
        templateUrl: String = "https://example.com/storyboard/$M/thumb.jpg",
        width: Int = 320, height: Int = 180,
        count: Int = 4, interval: Int = 100,
        storyboardWidth: Int = 1280, storyboardHeight: Int = 720,
        storyboardCount: Int = 2
    ) throws -> Storyboard {
        let json = [
            "url": templateUrl.replacingOccurrences(of: "$M", with: "0"),
            "templateUrl": templateUrl,
            "width": width, "height": height,
            "count": count, "interval": interval,
            "storyboardWidth": storyboardWidth, "storyboardHeight": storyboardHeight,
            "storyboardCount": storyboardCount
        ] as [String: Any]
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(Storyboard.self, from: data)
    }

    @Test func framePositionFirstFrame() throws {
        let sb = try makeStoryboard()
        let pos = sb.framePosition(at: 0)
        #expect(pos?.sheet == 0)
        #expect(pos?.row == 0)
        #expect(pos?.col == 0)
    }

    @Test func framePositionWithinSheet() throws {
        let sb = try makeStoryboard()
        #expect(sb.framePosition(at: 100)?.col == 1)
        #expect(sb.framePosition(at: 200)?.col == 2)
        #expect(sb.framePosition(at: 300)?.col == 3)
        #expect(sb.framePosition(at: 350)?.row == 0)
    }

    @Test func framePositionRollsToNextSheet() throws {
        let sb = try makeStoryboard()
        let pos = sb.framePosition(at: 400)
        #expect(pos?.sheet == 1)
        #expect(pos?.col == 0)
    }

    @Test func framePositionMultiRowSheet() throws {
        let sb = try makeStoryboard(count: 4, storyboardWidth: 960)
        #expect(sb.framePosition(at: 200)?.col == 2)
        #expect(sb.framePosition(at: 300)?.row == 1)
        #expect(sb.framePosition(at: 300)?.col == 0)
    }

    @Test func framePositionNilForInvalidGeometry() throws {
        let zeroInterval = try makeStoryboard(interval: 0)
        #expect(zeroInterval.framePosition(at: 10) == nil)

        let zeroCount = try makeStoryboard(count: 0)
        #expect(zeroCount.framePosition(at: 10) == nil)

        let tinySheet = try makeStoryboard(width: 320, storyboardWidth: 100)
        #expect(tinySheet.framePosition(at: 10) == nil)
    }

    @Test func sheetURLSubstitutesPlaceholder() throws {
        let sb = try makeStoryboard()
        #expect(sb.sheetURL(index: 2)?.absoluteString == "https://example.com/storyboard/2/thumb.jpg")
    }
}
