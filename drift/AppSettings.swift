import Foundation

@Observable final class AppSettings {
    static let shared = AppSettings()

    // API
    var primaryInstance: String = "" {
        didSet { UserDefaults.standard.set(primaryInstance, forKey: "primaryInstance") }
    }
    var useOnlyPrimary: Bool = false {
        didSet { UserDefaults.standard.set(useOnlyPrimary, forKey: "useOnlyPrimary") }
    }
    var requestTimeout: Double = 10 {
        didSet { UserDefaults.standard.set(requestTimeout, forKey: "requestTimeout") }
    }
    var trendingRegion: String = "US" {
        didSet { UserDefaults.standard.set(trendingRegion, forKey: "trendingRegion") }
    }

    // Playback
    var ytDlpCustomPath: String = "" {
        didSet { UserDefaults.standard.set(ytDlpCustomPath, forKey: "ytDlpCustomPath") }
    }
    var preferredQuality: String = "best" {
        didSet { UserDefaults.standard.set(preferredQuality, forKey: "preferredQuality") }
    }
    var defaultPlaybackSpeed: Float = 1.0 {
        didSet { UserDefaults.standard.set(defaultPlaybackSpeed, forKey: "defaultPlaybackSpeed") }
    }
    var loopVideos: Bool = false {
        didSet { UserDefaults.standard.set(loopVideos, forKey: "loopVideos") }
    }
    var autoPlay: Bool = true {
        didSet { UserDefaults.standard.set(autoPlay, forKey: "autoPlay") }
    }

    // Library
    var maxHistoryCount: Int = 200 {
        didSet { UserDefaults.standard.set(maxHistoryCount, forKey: "maxHistoryCount") }
    }
    var defaultViewMode: String = "grid" {
        didSet { UserDefaults.standard.set(defaultViewMode, forKey: "defaultViewMode") }
    }

    // Privacy / SponsorBlock
    var sponsorBlockEnabled: Bool = true {
        didSet { UserDefaults.standard.set(sponsorBlockEnabled, forKey: "sponsorBlockEnabled") }
    }
    var sponsorBlockCategories: [String] = ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"] {
        didSet { UserDefaults.standard.set(sponsorBlockCategories, forKey: "sponsorBlockCategories") }
    }

    // ponytail: singleton so InvidiousAPI (static enum) can read without env plumbing
    private init() {
        let d = UserDefaults.standard
        if let v = d.string(forKey: "primaryInstance") { primaryInstance = v }
        if d.object(forKey: "useOnlyPrimary") != nil { useOnlyPrimary = d.bool(forKey: "useOnlyPrimary") }
        let t = d.double(forKey: "requestTimeout"); if t > 0 { requestTimeout = t }
        if let v = d.string(forKey: "trendingRegion") { trendingRegion = v }
        if let v = d.string(forKey: "ytDlpCustomPath") { ytDlpCustomPath = v }
        if let v = d.string(forKey: "preferredQuality") { preferredQuality = v }
        let spd = d.float(forKey: "defaultPlaybackSpeed"); if spd > 0 { defaultPlaybackSpeed = spd }
        if d.object(forKey: "loopVideos") != nil { loopVideos = d.bool(forKey: "loopVideos") }
        if d.object(forKey: "autoPlay") != nil { autoPlay = d.bool(forKey: "autoPlay") }
        let cnt = d.integer(forKey: "maxHistoryCount"); if cnt > 0 { maxHistoryCount = cnt }
        if let vm = d.string(forKey: "defaultViewMode") { defaultViewMode = vm }
        if d.object(forKey: "sponsorBlockEnabled") != nil { sponsorBlockEnabled = d.bool(forKey: "sponsorBlockEnabled") }
        if let cats = d.stringArray(forKey: "sponsorBlockCategories") { sponsorBlockCategories = cats }
    }

    func toggleSponsorCategory(_ id: String) {
        if sponsorBlockCategories.contains(id) {
            sponsorBlockCategories.removeAll { $0 == id }
        } else {
            sponsorBlockCategories.append(id)
        }
    }

    func resetToDefaults() {
        primaryInstance = ""; useOnlyPrimary = false; requestTimeout = 10; trendingRegion = "US"
        ytDlpCustomPath = ""; preferredQuality = "best"
        defaultPlaybackSpeed = 1.0; loopVideos = false; autoPlay = true
        maxHistoryCount = 200; defaultViewMode = "grid"
        sponsorBlockEnabled = true
        sponsorBlockCategories = ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"]
    }
}
