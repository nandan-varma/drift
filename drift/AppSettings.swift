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

    // Discovery
    var trendingType: String = "default" {
        didSet { UserDefaults.standard.set(trendingType, forKey: "trendingType") }
    }
    var showPopularFeed: Bool = true {
        didSet { UserDefaults.standard.set(showPopularFeed, forKey: "showPopularFeed") }
    }

    // Search defaults
    var searchSortBy: String = "relevance" {
        didSet { UserDefaults.standard.set(searchSortBy, forKey: "searchSortBy") }
    }
    var searchDurationFilter: String = "" {
        didSet { UserDefaults.standard.set(searchDurationFilter, forKey: "searchDurationFilter") }
    }
    var searchDateFilter: String = "" {
        didSet { UserDefaults.standard.set(searchDateFilter, forKey: "searchDateFilter") }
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
    var resumePlayback: Bool = true {
        didSet { UserDefaults.standard.set(resumePlayback, forKey: "resumePlayback") }
    }

    // Library
    var maxHistoryCount: Int = 200 {
        didSet { UserDefaults.standard.set(maxHistoryCount, forKey: "maxHistoryCount") }
    }
    var defaultViewMode: String = "grid" {
        didSet { UserDefaults.standard.set(defaultViewMode, forKey: "defaultViewMode") }
    }

    // Continue Watching
    var continueWatchingEnabled: Bool = true {
        didSet { UserDefaults.standard.set(continueWatchingEnabled, forKey: "continueWatchingEnabled") }
    }
    var continueWatchingMinPct: Double = 5.0 {
        didSet { UserDefaults.standard.set(continueWatchingMinPct, forKey: "continueWatchingMinPct") }
    }
    var continueWatchingMaxPct: Double = 90.0 {
        didSet { UserDefaults.standard.set(continueWatchingMaxPct, forKey: "continueWatchingMaxPct") }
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
        if let v = d.string(forKey: "trendingType") { trendingType = v }
        if d.object(forKey: "showPopularFeed") != nil { showPopularFeed = d.bool(forKey: "showPopularFeed") }
        if let v = d.string(forKey: "searchSortBy") { searchSortBy = v }
        if let v = d.string(forKey: "searchDurationFilter") { searchDurationFilter = v }
        if let v = d.string(forKey: "searchDateFilter") { searchDateFilter = v }
        if let v = d.string(forKey: "ytDlpCustomPath") { ytDlpCustomPath = v }
        if let v = d.string(forKey: "preferredQuality") { preferredQuality = v }
        let spd = d.float(forKey: "defaultPlaybackSpeed"); if spd > 0 { defaultPlaybackSpeed = spd }
        if d.object(forKey: "loopVideos") != nil { loopVideos = d.bool(forKey: "loopVideos") }
        if d.object(forKey: "autoPlay") != nil { autoPlay = d.bool(forKey: "autoPlay") }
        if d.object(forKey: "resumePlayback") != nil { resumePlayback = d.bool(forKey: "resumePlayback") }
        let cnt = d.integer(forKey: "maxHistoryCount"); if cnt > 0 { maxHistoryCount = cnt }
        if let vm = d.string(forKey: "defaultViewMode") { defaultViewMode = vm }
        if d.object(forKey: "continueWatchingEnabled") != nil { continueWatchingEnabled = d.bool(forKey: "continueWatchingEnabled") }
        let cwMin = d.double(forKey: "continueWatchingMinPct"); if cwMin > 0 { continueWatchingMinPct = cwMin }
        let cwMax = d.double(forKey: "continueWatchingMaxPct"); if cwMax > 0 { continueWatchingMaxPct = cwMax }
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
        trendingType = "default"; showPopularFeed = true
        searchSortBy = "relevance"; searchDurationFilter = ""; searchDateFilter = ""
        ytDlpCustomPath = ""; preferredQuality = "best"
        defaultPlaybackSpeed = 1.0; loopVideos = false; autoPlay = true; resumePlayback = true
        maxHistoryCount = 200; defaultViewMode = "grid"
        continueWatchingEnabled = true; continueWatchingMinPct = 5.0; continueWatchingMaxPct = 90.0
        sponsorBlockEnabled = true
        sponsorBlockCategories = ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"]
    }
}
