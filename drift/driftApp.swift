import SwiftUI

@main
struct DriftApp: App {
    @State private var store = SubscriptionStore()
    @State private var settings = AppSettings.shared
    @State private var watchStore = WatchStore.shared
    @State private var showYtDlpAlert = false

    init() {
        URLCache.shared = URLCache(
            memoryCapacity: 64 * 1024 * 1024,
            diskCapacity: 512 * 1024 * 1024,
            directory: nil
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(settings)
                .environment(watchStore)
                .environment(\.apiClient, InvidiousAPIClient.shared)
                .onAppear {
                    Task.detached {
                        let installed = YtDlpBridge.checkInstalled()
                        await MainActor.run { showYtDlpAlert = !installed }
                    }
                }
                .alert("yt-dlp Required for Playback", isPresented: $showYtDlpAlert) {
                    Button("OK") {}
                } message: {
                    Text("Install yt-dlp to watch videos:\n\nbrew install yt-dlp\n\nYou can browse content without it.")
                }
        }
        .commands { PlaybackCommands() }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(watchStore)
        }
    }
}

// MARK: - Playback menu

struct PlaybackCommands: Commands {
    @FocusedValue(\.playerController) var ctrl

    var body: some Commands {
        CommandMenu("Playback") {
            Button("Play / Pause") { ctrl?.togglePlayPause() }
                .disabled(ctrl?.player == nil)

            Divider()

            Button("Skip Back 10 Seconds") { ctrl?.seek(by: -10) }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(ctrl?.player == nil)

            Button("Skip Forward 10 Seconds") { ctrl?.seek(by: 10) }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(ctrl?.player == nil)

            Button("Skip Back 5 Seconds") { ctrl?.seek(by: -5) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(ctrl?.player == nil)

            Button("Skip Forward 5 Seconds") { ctrl?.seek(by: 5) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(ctrl?.player == nil)

            Divider()

            Button("Mute / Unmute") { ctrl?.toggleMute() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(ctrl?.player == nil)

            Button("Enter / Exit Full Screen") { ctrl?.enterFullScreen() }
                .disabled(ctrl?.player == nil)

            Divider()

            Button("Copy Frame") { ctrl?.captureFrame() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(ctrl?.player == nil)

            Button("Copy Link") { ctrl?.copyLink() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(ctrl?.videoId.isEmpty ?? true)
        }
    }
}
