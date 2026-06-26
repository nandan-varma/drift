import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            APISettingsTab()
                .tabItem { Label("API", systemImage: "network") }
            PlaybackSettingsTab()
                .tabItem { Label("Playback", systemImage: "play.circle") }
            PrivacySettingsTab()
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
            AboutSettingsTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 500, height: 380)
    }
}

// MARK: - API Tab

private struct APISettingsTab: View {
    @Bindable private var settings = AppSettings.shared
    @State private var testState: TestState = .idle

    private enum TestState: Equatable {
        case idle, testing
        case ok(String, Int)   // instance URL, latency ms
        case fail(String)      // error message
    }

    var body: some View {
        Form {
            Section("Instance") {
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
                            Label("Connected (\(ms)ms)", systemImage: "checkmark.circle.fill")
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
                    Text("\(Int(settings.requestTimeout))s")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: $settings.requestTimeout, in: 5...60, step: 5)
                    .labelsHidden()
            }

            Section("Content") {
                Picker("Trending Region", selection: $settings.trendingRegion) {
                    ForEach(trendingRegions, id: \.0) { code, name in
                        Text(name).tag(code)
                    }
                }
                .pickerStyle(.menu)
            }

            Section("Built-in Instances") {
                ForEach(InvidiousAPI.defaultInstances, id: \.self) { inst in
                    Text(inst).font(.caption).foregroundStyle(.secondary)
                }
                Text("These are tried in order when no primary instance is set.")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func runTest() async {
        let target = settings.primaryInstance.trimmingCharacters(in: .whitespacesAndNewlines)
        let instance = target.isEmpty ? InvidiousAPI.defaultInstances[0] : target
        let result = await InvidiousAPI.testInstance(instance)
        switch result {
        case .success(let (inst, ms)): testState = .ok(inst, ms)
        case .failure(let e): testState = .fail(e.localizedDescription)
        }
    }
}

private let trendingRegions: [(String, String)] = [
    ("US", "🇺🇸 United States"), ("GB", "🇬🇧 United Kingdom"), ("CA", "🇨🇦 Canada"),
    ("AU", "🇦🇺 Australia"),    ("NZ", "🇳🇿 New Zealand"),    ("IE", "🇮🇪 Ireland"),
    ("DE", "🇩🇪 Germany"),      ("FR", "🇫🇷 France"),          ("IT", "🇮🇹 Italy"),
    ("ES", "🇪🇸 Spain"),        ("NL", "🇳🇱 Netherlands"),     ("SE", "🇸🇪 Sweden"),
    ("NO", "🇳🇴 Norway"),       ("JP", "🇯🇵 Japan"),           ("KR", "🇰🇷 South Korea"),
    ("IN", "🇮🇳 India"),        ("SG", "🇸🇬 Singapore"),       ("BR", "🇧🇷 Brazil"),
]

// MARK: - Playback Tab

private struct PlaybackSettingsTab: View {
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("yt-dlp") {
                LabeledContent("Status") {
                    if YtDlpBridge.checkInstalled() {
                        Label(YtDlpBridge.effectivePath ?? "installed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green).font(.callout)
                            .lineLimit(1).truncationMode(.middle)
                    } else {
                        Label("Not found", systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red).font(.callout)
                    }
                }
                TextField("/opt/homebrew/bin/yt-dlp", text: $settings.ytDlpCustomPath)
                    .textFieldStyle(.roundedBorder)
                    .help("Custom path to yt-dlp binary — leave blank for auto-detect")
                if !YtDlpBridge.checkInstalled() {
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
                Text("Lower quality = faster stream start.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Button("Reset All Settings to Defaults") { settings.resetToDefaults() }
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - Privacy Tab

private struct PrivacySettingsTab: View {
    @Bindable private var settings = AppSettings.shared

    private let allCategories: [(id: String, label: String, detail: String)] = [
        ("sponsor",        "Sponsor",                "Paid promotions embedded in the video"),
        ("selfpromo",      "Self-promotion",          "Unpaid channel promotion"),
        ("interaction",    "Interaction reminder",    "Like, subscribe, and bell reminders"),
        ("intro",          "Intro / animation",       "Intro music or channel animation"),
        ("outro",          "Outro / credits",         "End-screen cards and credits"),
        ("preview",        "Preview / recap",         "Previews, recaps, or spoilers"),
        ("music_offtopic", "Music: non-music section","Non-music content in music videos"),
        ("filler",         "Filler / tangent",        "Off-topic filler content"),
    ]

    var body: some View {
        Form {
            Section("SponsorBlock") {
                Toggle("Skip sponsor segments automatically", isOn: $settings.sponsorBlockEnabled)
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

// MARK: - About Tab

private struct AboutSettingsTab: View {
    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("drift").font(.title2.bold())
                        Text("Version \(appVersion) (\(buildNumber))")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Powered by") {
                LabeledContent("Invidious", value: "Open-source YouTube front-end API")
                LabeledContent("yt-dlp", value: "Video stream extraction")
                LabeledContent("SponsorBlock", value: "Community segment database")
                LabeledContent("AVKit", value: "Native macOS playback")
            }

            Section("Privacy") {
                Text("drift collects no data. Requests go directly to your configured Invidious instance. SponsorBlock requests go to sponsor.ajay.app with only the video ID.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
