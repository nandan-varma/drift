import Foundation
import Testing

@testable import drift

@Suite(.serialized)
struct AppSettingsTests {

    @Test func primaryInstanceRoundTrips() {
        let settings = AppSettings.shared
        let original = settings.primaryInstance
        defer { settings.primaryInstance = original }

        settings.primaryInstance = "https://example.test"
        #expect(settings.primaryInstance == "https://example.test")
        #expect(UserDefaults.standard.string(forKey: "primaryInstance") == "https://example.test")
    }

    @Test func requestTimeoutRoundTrips() {
        let settings = AppSettings.shared
        let original = settings.requestTimeout
        defer { settings.requestTimeout = original }

        settings.requestTimeout = 42
        #expect(settings.requestTimeout == 42)
        #expect(UserDefaults.standard.double(forKey: "requestTimeout") == 42)
    }

    @Test func videoSidebarVisibleRoundTrips() {
        let settings = AppSettings.shared
        let original = settings.videoSidebarVisible
        defer { settings.videoSidebarVisible = original }

        settings.videoSidebarVisible = true
        #expect(settings.videoSidebarVisible)
        #expect(UserDefaults.standard.bool(forKey: "videoSidebarVisible"))
    }

    @Test func sponsorBlockCategoryToggleAddsAndRemoves() {
        let settings = AppSettings.shared
        let original = settings.sponsorBlockCategories
        defer { settings.sponsorBlockCategories = original }

        settings.sponsorBlockCategories = ["sponsor"]
        settings.toggleSponsorCategory("intro")
        #expect(settings.sponsorBlockCategories.contains("intro"))

        settings.toggleSponsorCategory("intro")
        #expect(!settings.sponsorBlockCategories.contains("intro"))
    }

    @Test func resetToDefaultsRestoresEveryProperty() {
        let settings = AppSettings.shared
        let snapshot = (
            primaryInstance: settings.primaryInstance,
            useOnlyPrimary: settings.useOnlyPrimary,
            requestTimeout: settings.requestTimeout,
            loopVideos: settings.loopVideos,
            videoSidebarVisible: settings.videoSidebarVisible,
            sponsorBlockCategories: settings.sponsorBlockCategories
        )
        defer {
            settings.primaryInstance = snapshot.primaryInstance
            settings.useOnlyPrimary = snapshot.useOnlyPrimary
            settings.requestTimeout = snapshot.requestTimeout
            settings.loopVideos = snapshot.loopVideos
            settings.videoSidebarVisible = snapshot.videoSidebarVisible
            settings.sponsorBlockCategories = snapshot.sponsorBlockCategories
        }

        settings.primaryInstance = "https://example.test"
        settings.useOnlyPrimary = true
        settings.requestTimeout = 55
        settings.loopVideos = true
        settings.videoSidebarVisible = true
        settings.sponsorBlockCategories = []

        settings.resetToDefaults()

        #expect(settings.primaryInstance.isEmpty)
        #expect(!settings.useOnlyPrimary)
        #expect(settings.requestTimeout == 10)
        #expect(!settings.loopVideos)
        #expect(!settings.videoSidebarVisible)
        #expect(settings.sponsorBlockCategories == ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"])
    }

    @Test func concurrentReadsAndWritesDoNotCrash() async {
        let settings = AppSettings.shared
        let original = settings.requestTimeout
        defer { settings.requestTimeout = original }

        await withTaskGroup(of: Void.self) { group in
            for i in 0..<50 {
                group.addTask { settings.requestTimeout = Double(i + 1) }
                group.addTask { _ = settings.requestTimeout }
            }
        }
    }
}
