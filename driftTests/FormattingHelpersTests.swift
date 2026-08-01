import Foundation
import Testing

@testable import drift

struct FormattingHelpersTests {

    @Test func formatDurationBasic() {
        #expect(formatDuration(0) == "0:00")
        #expect(formatDuration(30) == "0:30")
        #expect(formatDuration(60) == "1:00")
        #expect(formatDuration(90) == "1:30")
        #expect(formatDuration(3600) == "1:00:00")
        #expect(formatDuration(3661) == "1:01:01")
    }

    @Test func formatCountBasic() {
        #expect(formatCount(0) == "0")
        #expect(formatCount(500) == "500")
        #expect(formatCount(1000) == "1.0K")
        #expect(formatCount(1500) == "1.5K")
        #expect(formatCount(1000000) == "1.0M")
        #expect(formatCount(2500000) == "2.5M")
    }

    @Test func speedLabelBasic() {
        #expect(speedLabel(0.25) == "0.25×")
        #expect(speedLabel(1.0) == "1× (Normal)")
        #expect(speedLabel(2.0) == "2×")
        #expect(speedLabel(1.5) == "1.5×")
    }
}
