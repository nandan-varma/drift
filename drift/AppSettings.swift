import Foundation
import os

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
        static let videoSidebarVisible = false
        static let continueWatchingEnabled = true
        static let continueWatchingMinPct: Double = 5.0
        static let continueWatchingMaxPct: Double = 90.0
        static let captionsEnabled = false
        static let captionLanguage = "en"
        static let sponsorBlockEnabled = true
        static let sponsorBlockCategories = ["sponsor", "selfpromo", "interaction", "intro", "outro", "preview"]
    }

    private struct Storage {
        var primaryInstance = Default.primaryInstance
        var useOnlyPrimary = Default.useOnlyPrimary
        var requestTimeout = Default.requestTimeout
        var trendingRegion = Default.trendingRegion
        var trendingType = Default.trendingType
        var showPopularFeed = Default.showPopularFeed
        var searchSortBy = Default.searchSortBy
        var searchDurationFilter = Default.searchDurationFilter
        var searchDateFilter = Default.searchDateFilter
        var ytDlpCustomPath = Default.ytDlpCustomPath
        var preferredQuality = Default.preferredQuality
        var defaultPlaybackSpeed = Default.defaultPlaybackSpeed
        var loopVideos = Default.loopVideos
        var autoPlay = Default.autoPlay
        var resumePlayback = Default.resumePlayback
        var maxHistoryCount = Default.maxHistoryCount
        var defaultViewMode = Default.defaultViewMode
        var videoSidebarVisible = Default.videoSidebarVisible
        var continueWatchingEnabled = Default.continueWatchingEnabled
        var continueWatchingMinPct = Default.continueWatchingMinPct
        var continueWatchingMaxPct = Default.continueWatchingMaxPct
        var captionsEnabled = Default.captionsEnabled
        var captionLanguage = Default.captionLanguage
        var sponsorBlockEnabled = Default.sponsorBlockEnabled
        var sponsorBlockCategories = Default.sponsorBlockCategories
    }

    private let state: OSAllocatedUnfairLock<Storage>

    // MARK: - API
    var primaryInstance: String {
        get { access(keyPath: \.primaryInstance); return state.withLock { $0.primaryInstance } }
        set {
            withMutation(keyPath: \.primaryInstance) { state.withLock { $0.primaryInstance = newValue } }
            UserDefaults.standard.set(newValue, forKey: "primaryInstance")
        }
    }
    var useOnlyPrimary: Bool {
        get { access(keyPath: \.useOnlyPrimary); return state.withLock { $0.useOnlyPrimary } }
        set {
            withMutation(keyPath: \.useOnlyPrimary) { state.withLock { $0.useOnlyPrimary = newValue } }
            UserDefaults.standard.set(newValue, forKey: "useOnlyPrimary")
        }
    }
    var requestTimeout: Double {
        get { access(keyPath: \.requestTimeout); return state.withLock { $0.requestTimeout } }
        set {
            withMutation(keyPath: \.requestTimeout) { state.withLock { $0.requestTimeout = newValue } }
            UserDefaults.standard.set(newValue, forKey: "requestTimeout")
        }
    }
    var trendingRegion: String {
        get { access(keyPath: \.trendingRegion); return state.withLock { $0.trendingRegion } }
        set {
            withMutation(keyPath: \.trendingRegion) { state.withLock { $0.trendingRegion = newValue } }
            UserDefaults.standard.set(newValue, forKey: "trendingRegion")
        }
    }
    // MARK: - Discovery
    var trendingType: String {
        get { access(keyPath: \.trendingType); return state.withLock { $0.trendingType } }
        set {
            withMutation(keyPath: \.trendingType) { state.withLock { $0.trendingType = newValue } }
            UserDefaults.standard.set(newValue, forKey: "trendingType")
        }
    }
    var showPopularFeed: Bool {
        get { access(keyPath: \.showPopularFeed); return state.withLock { $0.showPopularFeed } }
        set {
            withMutation(keyPath: \.showPopularFeed) { state.withLock { $0.showPopularFeed = newValue } }
            UserDefaults.standard.set(newValue, forKey: "showPopularFeed")
        }
    }
    // MARK: - Search defaults
    var searchSortBy: String {
        get { access(keyPath: \.searchSortBy); return state.withLock { $0.searchSortBy } }
        set {
            withMutation(keyPath: \.searchSortBy) { state.withLock { $0.searchSortBy = newValue } }
            UserDefaults.standard.set(newValue, forKey: "searchSortBy")
        }
    }
    var searchDurationFilter: String {
        get { access(keyPath: \.searchDurationFilter); return state.withLock { $0.searchDurationFilter } }
        set {
            withMutation(keyPath: \.searchDurationFilter) { state.withLock { $0.searchDurationFilter = newValue } }
            UserDefaults.standard.set(newValue, forKey: "searchDurationFilter")
        }
    }
    var searchDateFilter: String {
        get { access(keyPath: \.searchDateFilter); return state.withLock { $0.searchDateFilter } }
        set {
            withMutation(keyPath: \.searchDateFilter) { state.withLock { $0.searchDateFilter = newValue } }
            UserDefaults.standard.set(newValue, forKey: "searchDateFilter")
        }
    }
    // MARK: - Playback
    var ytDlpCustomPath: String {
        get { access(keyPath: \.ytDlpCustomPath); return state.withLock { $0.ytDlpCustomPath } }
        set {
            withMutation(keyPath: \.ytDlpCustomPath) { state.withLock { $0.ytDlpCustomPath = newValue } }
            UserDefaults.standard.set(newValue, forKey: "ytDlpCustomPath")
        }
    }
    var preferredQuality: String {
        get { access(keyPath: \.preferredQuality); return state.withLock { $0.preferredQuality } }
        set {
            withMutation(keyPath: \.preferredQuality) { state.withLock { $0.preferredQuality = newValue } }
            UserDefaults.standard.set(newValue, forKey: "preferredQuality")
        }
    }
    var defaultPlaybackSpeed: Float {
        get { access(keyPath: \.defaultPlaybackSpeed); return state.withLock { $0.defaultPlaybackSpeed } }
        set {
            withMutation(keyPath: \.defaultPlaybackSpeed) { state.withLock { $0.defaultPlaybackSpeed = newValue } }
            UserDefaults.standard.set(newValue, forKey: "defaultPlaybackSpeed")
        }
    }
    var loopVideos: Bool {
        get { access(keyPath: \.loopVideos); return state.withLock { $0.loopVideos } }
        set {
            withMutation(keyPath: \.loopVideos) { state.withLock { $0.loopVideos = newValue } }
            UserDefaults.standard.set(newValue, forKey: "loopVideos")
        }
    }
    var autoPlay: Bool {
        get { access(keyPath: \.autoPlay); return state.withLock { $0.autoPlay } }
        set {
            withMutation(keyPath: \.autoPlay) { state.withLock { $0.autoPlay = newValue } }
            UserDefaults.standard.set(newValue, forKey: "autoPlay")
        }
    }
    var resumePlayback: Bool {
        get { access(keyPath: \.resumePlayback); return state.withLock { $0.resumePlayback } }
        set {
            withMutation(keyPath: \.resumePlayback) { state.withLock { $0.resumePlayback = newValue } }
            UserDefaults.standard.set(newValue, forKey: "resumePlayback")
        }
    }
    // MARK: - Library
    var maxHistoryCount: Int {
        get { access(keyPath: \.maxHistoryCount); return state.withLock { $0.maxHistoryCount } }
        set {
            withMutation(keyPath: \.maxHistoryCount) { state.withLock { $0.maxHistoryCount = newValue } }
            UserDefaults.standard.set(newValue, forKey: "maxHistoryCount")
        }
    }
    var defaultViewMode: String {
        get { access(keyPath: \.defaultViewMode); return state.withLock { $0.defaultViewMode } }
        set {
            withMutation(keyPath: \.defaultViewMode) { state.withLock { $0.defaultViewMode = newValue } }
            UserDefaults.standard.set(newValue, forKey: "defaultViewMode")
        }
    }
    var videoSidebarVisible: Bool {
        get { access(keyPath: \.videoSidebarVisible); return state.withLock { $0.videoSidebarVisible } }
        set {
            withMutation(keyPath: \.videoSidebarVisible) { state.withLock { $0.videoSidebarVisible = newValue } }
            UserDefaults.standard.set(newValue, forKey: "videoSidebarVisible")
        }
    }
    // MARK: - Continue Watching
    var continueWatchingEnabled: Bool {
        get { access(keyPath: \.continueWatchingEnabled); return state.withLock { $0.continueWatchingEnabled } }
        set {
            withMutation(keyPath: \.continueWatchingEnabled) { state.withLock { $0.continueWatchingEnabled = newValue } }
            UserDefaults.standard.set(newValue, forKey: "continueWatchingEnabled")
        }
    }
    var continueWatchingMinPct: Double {
        get { access(keyPath: \.continueWatchingMinPct); return state.withLock { $0.continueWatchingMinPct } }
        set {
            withMutation(keyPath: \.continueWatchingMinPct) { state.withLock { $0.continueWatchingMinPct = newValue } }
            UserDefaults.standard.set(newValue, forKey: "continueWatchingMinPct")
        }
    }
    var continueWatchingMaxPct: Double {
        get { access(keyPath: \.continueWatchingMaxPct); return state.withLock { $0.continueWatchingMaxPct } }
        set {
            withMutation(keyPath: \.continueWatchingMaxPct) { state.withLock { $0.continueWatchingMaxPct = newValue } }
            UserDefaults.standard.set(newValue, forKey: "continueWatchingMaxPct")
        }
    }
    // MARK: - Captions
    var captionsEnabled: Bool {
        get { access(keyPath: \.captionsEnabled); return state.withLock { $0.captionsEnabled } }
        set {
            withMutation(keyPath: \.captionsEnabled) { state.withLock { $0.captionsEnabled = newValue } }
            UserDefaults.standard.set(newValue, forKey: "captionsEnabled")
        }
    }
    var captionLanguage: String {
        get { access(keyPath: \.captionLanguage); return state.withLock { $0.captionLanguage } }
        set {
            withMutation(keyPath: \.captionLanguage) { state.withLock { $0.captionLanguage = newValue } }
            UserDefaults.standard.set(newValue, forKey: "captionLanguage")
        }
    }
    // MARK: - Privacy / SponsorBlock
    var sponsorBlockEnabled: Bool {
        get { access(keyPath: \.sponsorBlockEnabled); return state.withLock { $0.sponsorBlockEnabled } }
        set {
            withMutation(keyPath: \.sponsorBlockEnabled) { state.withLock { $0.sponsorBlockEnabled = newValue } }
            UserDefaults.standard.set(newValue, forKey: "sponsorBlockEnabled")
        }
    }
    var sponsorBlockCategories: [String] {
        get { access(keyPath: \.sponsorBlockCategories); return state.withLock { $0.sponsorBlockCategories } }
        set {
            withMutation(keyPath: \.sponsorBlockCategories) { state.withLock { $0.sponsorBlockCategories = newValue } }
            UserDefaults.standard.set(newValue, forKey: "sponsorBlockCategories")
        }
    }

    private init() {
        let d = UserDefaults.standard
        var s = Storage()
        Self.load("primaryInstance", from: d, into: &s.primaryInstance)
        Self.load("useOnlyPrimary", from: d, into: &s.useOnlyPrimary)
        Self.loadPositive("requestTimeout", from: d, into: &s.requestTimeout)
        Self.load("trendingRegion", from: d, into: &s.trendingRegion)
        Self.load("trendingType", from: d, into: &s.trendingType)
        Self.load("showPopularFeed", from: d, into: &s.showPopularFeed)
        Self.load("searchSortBy", from: d, into: &s.searchSortBy)
        Self.load("searchDurationFilter", from: d, into: &s.searchDurationFilter)
        Self.load("searchDateFilter", from: d, into: &s.searchDateFilter)
        Self.load("ytDlpCustomPath", from: d, into: &s.ytDlpCustomPath)
        Self.load("preferredQuality", from: d, into: &s.preferredQuality)
        Self.loadPositive("defaultPlaybackSpeed", from: d, into: &s.defaultPlaybackSpeed)
        Self.load("loopVideos", from: d, into: &s.loopVideos)
        Self.load("autoPlay", from: d, into: &s.autoPlay)
        Self.load("resumePlayback", from: d, into: &s.resumePlayback)
        Self.loadPositive("maxHistoryCount", from: d, into: &s.maxHistoryCount)
        Self.load("defaultViewMode", from: d, into: &s.defaultViewMode)
        Self.load("videoSidebarVisible", from: d, into: &s.videoSidebarVisible)
        Self.load("continueWatchingEnabled", from: d, into: &s.continueWatchingEnabled)
        Self.loadPositive("continueWatchingMinPct", from: d, into: &s.continueWatchingMinPct)
        Self.loadPositive("continueWatchingMaxPct", from: d, into: &s.continueWatchingMaxPct)
        Self.load("sponsorBlockEnabled", from: d, into: &s.sponsorBlockEnabled)
        Self.load("sponsorBlockCategories", from: d, into: &s.sponsorBlockCategories)
        Self.load("captionsEnabled", from: d, into: &s.captionsEnabled)
        Self.load("captionLanguage", from: d, into: &s.captionLanguage)
        state = OSAllocatedUnfairLock(initialState: s)
    }

    private static func load<T>(_ key: String, from d: UserDefaults, into dst: inout T) {
        if let v = d.object(forKey: key) as? T { dst = v }
    }

    private static func loadPositive(_ key: String, from d: UserDefaults, into dst: inout Double) {
        if let v = d.object(forKey: key) as? Double, v > 0 { dst = v }
    }

    private static func loadPositive(_ key: String, from d: UserDefaults, into dst: inout Float) {
        if let v = d.object(forKey: key) as? Float, v > 0 { dst = v }
    }

    private static func loadPositive(_ key: String, from d: UserDefaults, into dst: inout Int) {
        if let v = d.object(forKey: key) as? Int, v > 0 { dst = v }
    }

    func toggleSponsorCategory(_ id: String) {
        var categories = sponsorBlockCategories
        if categories.contains(id) {
            categories.removeAll { $0 == id }
        } else {
            categories.append(id)
        }
        sponsorBlockCategories = categories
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
        videoSidebarVisible = Default.videoSidebarVisible
        continueWatchingEnabled = Default.continueWatchingEnabled
        continueWatchingMinPct = Default.continueWatchingMinPct
        continueWatchingMaxPct = Default.continueWatchingMaxPct
        sponsorBlockEnabled = Default.sponsorBlockEnabled
        sponsorBlockCategories = Default.sponsorBlockCategories
        captionsEnabled = Default.captionsEnabled
        captionLanguage = Default.captionLanguage
    }
}
