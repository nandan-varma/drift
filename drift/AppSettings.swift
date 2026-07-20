import Foundation

@Observable final class AppSettings {
    static let shared = AppSettings()

    private enum Default {
        static let primaryInstance = ""
        static let useOnlyPrimary = false
        static let requestTimeout: Double = 10
        static let trendingRegion = "US"
        static let trendingType = "default"
        static let showPopularFeed = true
        static let searchSortBy = "relevance"
        static let searchDurationFilter = ""
        static let searchDateFilter = ""
        static let ytDlpCustomPath = ""
        static let preferredQuality = "best"
        static let defaultPlaybackSpeed: Float = 1.0
        static let loopVideos = false
        static let autoPlay = true
        static let resumePlayback = true
        static let maxHistoryCount = 200
        static let defaultViewMode = "grid"
        static let continueWatchingEnabled = true
        static let continueWatchingMinPct: Double = 5.0
        static let continueWatchingMaxPct: Double = 90.0
        static let captionsEnabled = false
        static let captionLanguage = "en"
        static let sponsorBlockEnabled = true
        static let sponsorBlockCategories = ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"]
    }

    // API
    var primaryInstance: String = Default.primaryInstance {
        didSet { UserDefaults.standard.set(primaryInstance, forKey: "primaryInstance") }
    }
    var useOnlyPrimary: Bool = Default.useOnlyPrimary {
        didSet { UserDefaults.standard.set(useOnlyPrimary, forKey: "useOnlyPrimary") }
    }
    var requestTimeout: Double = Default.requestTimeout {
        didSet { UserDefaults.standard.set(requestTimeout, forKey: "requestTimeout") }
    }
    var trendingRegion: String = Default.trendingRegion {
        didSet { UserDefaults.standard.set(trendingRegion, forKey: "trendingRegion") }
    }

    // Discovery
    var trendingType: String = Default.trendingType {
        didSet { UserDefaults.standard.set(trendingType, forKey: "trendingType") }
    }
    var showPopularFeed: Bool = Default.showPopularFeed {
        didSet { UserDefaults.standard.set(showPopularFeed, forKey: "showPopularFeed") }
    }

    // Search defaults
    var searchSortBy: String = Default.searchSortBy {
        didSet { UserDefaults.standard.set(searchSortBy, forKey: "searchSortBy") }
    }
    var searchDurationFilter: String = Default.searchDurationFilter {
        didSet { UserDefaults.standard.set(searchDurationFilter, forKey: "searchDurationFilter") }
    }
    var searchDateFilter: String = Default.searchDateFilter {
        didSet { UserDefaults.standard.set(searchDateFilter, forKey: "searchDateFilter") }
    }

    // Playback
    var ytDlpCustomPath: String = Default.ytDlpCustomPath {
        didSet { UserDefaults.standard.set(ytDlpCustomPath, forKey: "ytDlpCustomPath") }
    }
    var preferredQuality: String = Default.preferredQuality {
        didSet { UserDefaults.standard.set(preferredQuality, forKey: "preferredQuality") }
    }
    var defaultPlaybackSpeed: Float = Default.defaultPlaybackSpeed {
        didSet { UserDefaults.standard.set(defaultPlaybackSpeed, forKey: "defaultPlaybackSpeed") }
    }
    var loopVideos: Bool = Default.loopVideos {
        didSet { UserDefaults.standard.set(loopVideos, forKey: "loopVideos") }
    }
    var autoPlay: Bool = Default.autoPlay {
        didSet { UserDefaults.standard.set(autoPlay, forKey: "autoPlay") }
    }
    var resumePlayback: Bool = Default.resumePlayback {
        didSet { UserDefaults.standard.set(resumePlayback, forKey: "resumePlayback") }
    }

    // Library
    var maxHistoryCount: Int = Default.maxHistoryCount {
        didSet { UserDefaults.standard.set(maxHistoryCount, forKey: "maxHistoryCount") }
    }
    var defaultViewMode: String = Default.defaultViewMode {
        didSet { UserDefaults.standard.set(defaultViewMode, forKey: "defaultViewMode") }
    }

    // Continue Watching
    var continueWatchingEnabled: Bool = Default.continueWatchingEnabled {
        didSet { UserDefaults.standard.set(continueWatchingEnabled, forKey: "continueWatchingEnabled") }
    }
    var continueWatchingMinPct: Double = Default.continueWatchingMinPct {
        didSet { UserDefaults.standard.set(continueWatchingMinPct, forKey: "continueWatchingMinPct") }
    }
    var continueWatchingMaxPct: Double = Default.continueWatchingMaxPct {
        didSet { UserDefaults.standard.set(continueWatchingMaxPct, forKey: "continueWatchingMaxPct") }
    }

    // Captions
    var captionsEnabled: Bool = Default.captionsEnabled {
        didSet { UserDefaults.standard.set(captionsEnabled, forKey: "captionsEnabled") }
    }
    var captionLanguage: String = Default.captionLanguage {
        didSet { UserDefaults.standard.set(captionLanguage, forKey: "captionLanguage") }
    }

    // Privacy / SponsorBlock
    var sponsorBlockEnabled: Bool = Default.sponsorBlockEnabled {
        didSet { UserDefaults.standard.set(sponsorBlockEnabled, forKey: "sponsorBlockEnabled") }
    }
    var sponsorBlockCategories: [String] = Default.sponsorBlockCategories {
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
        if d.object(forKey: "captionsEnabled") != nil { captionsEnabled = d.bool(forKey: "captionsEnabled") }
        if let v = d.string(forKey: "captionLanguage") { captionLanguage = v }
    }

    func toggleSponsorCategory(_ id: String) {
        if sponsorBlockCategories.contains(id) {
            sponsorBlockCategories.removeAll { $0 == id }
        } else {
            sponsorBlockCategories.append(id)
        }
    }

    func resetToDefaults() {
        primaryInstance = Default.primaryInstance
        useOnlyPrimary = Default.useOnlyPrimary
        requestTimeout = Default.requestTimeout
        trendingRegion = Default.trendingRegion
        trendingType = Default.trendingType
        showPopularFeed = Default.showPopularFeed
        searchSortBy = Default.searchSortBy
        searchDurationFilter = Default.searchDurationFilter
        searchDateFilter = Default.searchDateFilter
        ytDlpCustomPath = Default.ytDlpCustomPath
        preferredQuality = Default.preferredQuality
        defaultPlaybackSpeed = Default.defaultPlaybackSpeed
        loopVideos = Default.loopVideos
        autoPlay = Default.autoPlay
        resumePlayback = Default.resumePlayback
        maxHistoryCount = Default.maxHistoryCount
        defaultViewMode = Default.defaultViewMode
        continueWatchingEnabled = Default.continueWatchingEnabled
        continueWatchingMinPct = Default.continueWatchingMinPct
        continueWatchingMaxPct = Default.continueWatchingMaxPct
        sponsorBlockEnabled = Default.sponsorBlockEnabled
        sponsorBlockCategories = Default.sponsorBlockCategories
        captionsEnabled = Default.captionsEnabled
        captionLanguage = Default.captionLanguage
    }
}
