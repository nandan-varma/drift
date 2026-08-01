import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gear") }
            ContentSettingsTab()
                .tabItem { Label("Content", systemImage: "globe") }
            PlaybackSettingsTab()
                .tabItem { Label("Playback", systemImage: "play.circle") }
            PrivacySettingsTab()
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
            APISettingsTab()
                .tabItem { Label("Connections", systemImage: "network") }
            ShortcutsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            AboutSettingsTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 580, height: 520)
    }
}

// MARK: - General Tab

private struct GeneralSettingsTab: View {
    @Bindable private var settings = AppSettings.shared
    @Environment(WatchStore.self) private var watchStore

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Default view", selection: $settings.defaultViewMode) {
                    Text("Grid").tag("grid")
                    Text("List").tag("list")
                }
                .pickerStyle(.segmented)
                .help("Layout when opening any feed")
            }

            Section("Continue Watching") {
                Toggle("Show Continue Watching row on Home", isOn: $settings.continueWatchingEnabled)
                if settings.continueWatchingEnabled {
                    LabeledContent("Show after") {
                        HStack(spacing: 6) {
                            Slider(value: $settings.continueWatchingMinPct, in: 1...20, step: 1)
                                .frame(width: 120)
                            Text("\(Int(settings.continueWatchingMinPct))% watched")
                                .monospacedDigit().frame(width: 90, alignment: .leading)
                        }
                    }
                    LabeledContent("Hide after") {
                        HStack(spacing: 6) {
                            Slider(value: $settings.continueWatchingMaxPct, in: 70...99, step: 1)
                                .frame(width: 120)
                            Text("\(Int(settings.continueWatchingMaxPct))% watched")
                                .monospacedDigit().frame(width: 90, alignment: .leading)
                        }
                    }
                }
            }

            Section("History") {
                LabeledContent("Keep up to") {
                    Stepper("\(settings.maxHistoryCount) videos",
                            value: $settings.maxHistoryCount, in: 10...500, step: 10)
                }
                let count = watchStore.history.count
                LabeledContent("Videos saved", value: "\(count)")
                Button("Clear Watch History", role: .destructive) {
                    watchStore.clearHistory()
                }
                .disabled(count == 0)
            }

            Section("Watch Later") {
                let wlCount = watchStore.watchLater.count
                LabeledContent("Saved", value: wlCount == 1 ? "1 video" : "\(wlCount) videos")
                if wlCount > 0 {
                    Button("Clear Watch Later", role: .destructive) {
                        watchStore.clearWatchLater()
                    }
                }
            }

            Section("Search") {
                let recentCount = (UserDefaults.standard.stringArray(forKey: "drift.recentSearches") ?? []).count
                LabeledContent("Recent searches", value: "\(recentCount)")
                Button("Clear Recent Searches", role: .destructive) {
                    UserDefaults.standard.removeObject(forKey: "drift.recentSearches")
                }
                .disabled(recentCount == 0)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - Content Tab

private struct ContentSettingsTab: View {
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("Trending") {
                Picker("Region", selection: $settings.trendingRegion) {
                    ForEach(trendingRegions, id: \.0) { code, name in
                        Text(name).tag(code)
                    }
                }
                .pickerStyle(.menu)
                .help("Country used for trending feed")

                Picker("Default category", selection: $settings.trendingType) {
                    Text("All").tag("default")
                    Text("Music").tag("music")
                    Text("Gaming").tag("gaming")
                    Text("News").tag("news")
                    Text("Movies").tag("movies")
                }
                .pickerStyle(.segmented)
                .help("Starting category for the Home feed")
            }

            Section("Popular Feed") {
                Toggle("Show Popular in sidebar", isOn: $settings.showPopularFeed)
                Text("Popular lists well-watched recent videos from your Invidious instance.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Search Defaults") {
                Picker("Default sort", selection: $settings.searchSortBy) {
                    Text("Relevance").tag("relevance")
                    Text("Latest").tag("upload_date")
                    Text("Most Viewed").tag("view_count")
                    Text("Top Rated").tag("rating")
                }

                Picker("Default duration filter", selection: $settings.searchDurationFilter) {
                    Text("Any Duration").tag("")
                    Text("Short  (< 4 min)").tag("short")
                    Text("Medium  (4–20 min)").tag("medium")
                    Text("Long  (> 20 min)").tag("long")
                }

                Picker("Default date filter", selection: $settings.searchDateFilter) {
                    Text("Any Time").tag("")
                    Text("Last Hour").tag("hour")
                    Text("Today").tag("today")
                    Text("This Week").tag("week")
                    Text("This Month").tag("month")
                    Text("This Year").tag("year")
                }

                Text("These are starting defaults. Filters can be changed per-search in the toolbar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

private let trendingRegions: [(String, String)] = [
    ("US", "🇺🇸 United States"), ("GB", "🇬🇧 United Kingdom"), ("CA", "🇨🇦 Canada"),
    ("AU", "🇦🇺 Australia"), ("NZ", "🇳🇿 New Zealand"), ("IE", "🇮🇪 Ireland"),
    ("DE", "🇩🇪 Germany"), ("FR", "🇫🇷 France"), ("IT", "🇮🇹 Italy"),
    ("ES", "🇪🇸 Spain"), ("NL", "🇳🇱 Netherlands"), ("SE", "🇸🇪 Sweden"),
    ("NO", "🇳🇴 Norway"), ("JP", "🇯🇵 Japan"), ("KR", "🇰🇷 South Korea"),
    ("IN", "🇮🇳 India"), ("SG", "🇸🇬 Singapore"), ("BR", "🇧🇷 Brazil"),
]

// MARK: - Playback Tab

private struct PlaybackSettingsTab: View {
    @Bindable private var settings = AppSettings.shared
    @State private var installState: Bool?
    @State private var installPath: String?

    private let speeds: [Float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        Form {
            Section("yt-dlp") {
                LabeledContent("Status") {
                    if let installState {
                        if installState {
                            Label(installPath ?? "installed", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green).font(.callout)
                                .lineLimit(1).truncationMode(.middle)
                        } else {
                            Label("Not found", systemImage: "xmark.circle.fill")
                                .foregroundStyle(.red).font(.callout)
                        }
                    } else {
                        Label("Checking…", systemImage: "magnifyingglass")
                            .foregroundStyle(.secondary).font(.callout)
                    }
                }
                TextField("/opt/homebrew/bin/yt-dlp", text: $settings.ytDlpCustomPath)
                    .textFieldStyle(.roundedBorder)
                    .help("Override yt-dlp path — leave blank for auto-detect")
                if installState == false {
                    Text("Install: brew install yt-dlp")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            Section("Video Quality") {
                Picker("Quality", selection: $settings.preferredQuality) {
                    ForEach(YtDlpBridge.qualityFormats, id: \.id) { q in
                        Text(q.label).tag(q.id)
                    }
                }
                .pickerStyle(.radioGroup)
            }

            Section("Behaviour") {
                Picker("Default speed", selection: $settings.defaultPlaybackSpeed) {
                    ForEach(speeds, id: \.self) { s in
                        Text(speedLabel(s)).tag(s)
                    }
                }
                Toggle("Auto-play on open", isOn: $settings.autoPlay)
                Toggle("Loop videos by default", isOn: $settings.loopVideos)
                Toggle("Resume from last position", isOn: $settings.resumePlayback)
                    .help("Seek to where you left off when reopening a video")
            }

            Section("Picture in Picture") {
                Text("Click the PiP icon in the bottom-right of the video player to start Picture in Picture. "
                     + "The video continues playing while you use other apps.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Button("Reset All Settings to Defaults") { settings.resetToDefaults() }
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .padding()
        .task { await refreshInstallState() }
        .onChange(of: settings.ytDlpCustomPath) {
            Task { await refreshInstallState() }
        }
    }

    private func refreshInstallState() async {
        let installed = await YtDlpBridge.checkInstalledAsync()
        installState = installed
        if installed { installPath = YtDlpBridge.effectivePath }
    }
}

// MARK: - Privacy Tab

private struct PrivacySettingsTab: View {
    @Bindable private var settings = AppSettings.shared

    private let allCategories: [(id: String, label: String, detail: String)] = [
        ("sponsor", "Sponsor", "Paid promotions embedded in video"),
        ("selfpromo", "Self-promotion", "Unpaid channel promotion"),
        ("interaction", "Interaction reminder", "Like, subscribe, and bell reminders"),
        ("intro", "Intro / animation", "Intro music or channel animation"),
        ("outro", "Outro / credits", "End-screen cards and credits"),
        ("preview", "Preview / recap", "Previews, recaps, or spoilers"),
        ("music_offtopic", "Music: non-music section", "Non-music content in music videos"),
        ("filler", "Filler / tangent", "Off-topic filler content"),
    ]

    var body: some View {
        Form {
            Section("SponsorBlock") {
                Toggle("Skip sponsor segments automatically", isOn: $settings.sponsorBlockEnabled)
                Text("Uses the community-powered SponsorBlock database. Only the video ID is sent to sponsor.ajay.app — no personal data.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if settings.sponsorBlockEnabled {
                Section("Categories to skip") {
                    ForEach(allCategories, id: \.id) { cat in
                        Toggle(isOn: Binding(
                            get: { settings.sponsorBlockCategories.contains(cat.id) },
                            set: { _ in settings.toggleSponsorCategory(cat.id) }
                        )) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(cat.label)
                                Text(cat.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .animation(.default, value: settings.sponsorBlockEnabled)
    }
}

// MARK: - API / Connections Tab

private struct APISettingsTab: View {
    @Bindable private var settings = AppSettings.shared
    @Environment(\.apiClient) private var api
    @State private var testState: TestState = .idle
    @State private var findState: FindState = .idle
    @State private var findResults: [(instance: String, latencyMs: Int)] = []

    private enum TestState: Equatable {
        case idle, testing
        case ok(String, Int)
        case fail(String)
    }

    private enum FindState: Equatable {
        case idle, finding
    }

    var body: some View {
        Form {
            Section("Invidious Instance") {
                TextField("https://inv.nadeko.net", text: $settings.primaryInstance)
                    .textFieldStyle(.roundedBorder)
                    .help("Leave blank to auto-rotate through built-in instances")
                Toggle("Only use this instance", isOn: $settings.useOnlyPrimary)
                    .disabled(settings.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                HStack(spacing: 10) {
                    Button("Test Connection") {
                        testState = .testing
                        Task { await runTest() }
                    }
                    .disabled(testState == .testing)
                    if case .testing = testState {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        switch testState {
                        case .ok(_, let ms):
                            Label("Connected (\(ms) ms)", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green).font(.callout)
                        case .fail(let msg):
                            Label(msg, systemImage: "xmark.circle.fill")
                                .foregroundStyle(.red).font(.callout)
                        default: EmptyView()
                        }
                    }
                }
            }

            Section("Performance") {
                HStack {
                    Text("Request Timeout")
                    Spacer()
                    Text("\(Int(settings.requestTimeout)) s")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: $settings.requestTimeout, in: 5...60, step: 5).labelsHidden()
                    .help("How long to wait before trying the next instance")
            }

            Section("Auto-Select") {
                HStack(spacing: 10) {
                    Button("Find Fastest Instance") {
                        findState = .finding
                        findResults = []
                        Task { await runFindFastest() }
                    }
                    .disabled(findState == .finding)
                    if findState == .finding {
                        ProgressView().scaleEffect(0.7)
                    }
                }
                if !findResults.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(findResults.enumerated()), id: \.offset) { _, result in
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green).font(.caption)
                                Text(result.instance)
                                    .font(.caption).foregroundStyle(.secondary)
                                Text("\(result.latencyMs) ms")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                Text("Tests all built-in instances and sets the fastest as your primary instance.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }

            Section("Built-in Instances") {
                ForEach(api.defaultInstances, id: \.self) { inst in
                    Text(inst).font(.caption).foregroundStyle(.secondary)
                }
                Text("Tried in order when no primary instance is set, or as fallback when one is.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func runTest() async {
        let target = settings.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines)
        let instance = target.isEmpty ? api.defaultInstances[0] : target
        switch await api.testInstance(instance) {
        case .success(let (inst, ms)): testState = .ok(inst, ms)
        case .failure(let e): testState = .fail(e.localizedDescription)
        }
    }

    private func runFindFastest() async {
        let results = await api.findFastestInstance(among: api.defaultInstances)
        findResults = results
        if let fastest = results.first {
            settings.primaryInstance = fastest.instance
            settings.useOnlyPrimary = false
        }
        findState = .idle
    }
}

// MARK: - Shortcuts Tab

private struct ShortcutsTab: View {
    private struct Row { let key: String; let action: String }

    private let playback: [Row] = [
        .init(key: "Space", action: "Play / Pause"),
        .init(key: "← / →", action: "Seek backward / forward"),
        .init(key: "↑ / ↓", action: "Volume up / down"),
        .init(key: "M", action: "Mute / Unmute"),
        .init(key: "F", action: "Enter fullscreen"),
        .init(key: "Escape", action: "Exit fullscreen"),
        .init(key: "⌘⇧L", action: "Copy video link"),
    ]

    private let navigation: [Row] = [
        .init(key: "⌘R", action: "Refresh current feed"),
        .init(key: "⌘[", action: "Navigate back"),
        .init(key: "⌘]", action: "Navigate forward"),
        .init(key: "⌘F", action: "Focus search bar"),
        .init(key: "⌘,", action: "Open Settings"),
        .init(key: "⌘W", action: "Close window"),
        .init(key: "⌘Q", action: "Quit drift"),
    ]

    var body: some View {
        Form {
            Section("Playback") {
                ForEach(playback, id: \.key) { shortcutRow(key: $0.key, action: $0.action) }
            }
            Section("Navigation") {
                ForEach(navigation, id: \.key) { shortcutRow(key: $0.key, action: $0.action) }
            }
            Section {
                Text("Space, arrow keys, and volume controls are handled by the native video player when it has focus. Click the player once to give it focus.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func shortcutRow(key: String, action: String) -> some View {
        HStack {
            Text(action)
            Spacer()
            Text(key)
                .font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
        }
    }
}

// MARK: - About Tab

private struct AboutSettingsTab: View {
    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 48)).foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("drift").font(.title2.bold())
                        Text("Version \(appVersion) (\(buildNumber))").foregroundStyle(.secondary)
                        Text("Native macOS YouTube client").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Powered by") {
                LabeledContent("Invidious", value: "Open-source YouTube front-end API")
                LabeledContent("yt-dlp", value: "Video stream extraction")
                LabeledContent("SponsorBlock", value: "Community segment database")
                LabeledContent("AVKit", value: "Native macOS playback + PiP")
            }

            Section("Privacy") {
                Text("drift collects no data. All requests go directly to your configured Invidious instance. "
                     + "SponsorBlock requests only send the video ID to sponsor.ajay.app.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
