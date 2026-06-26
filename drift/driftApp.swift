import SwiftUI

@main
struct driftApp: App {
    @State private var store = SubscriptionStore()
    @State private var settings = AppSettings.shared
    @State private var watchStore = WatchStore.shared
    @State private var showYtDlpAlert = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(settings)
                .environment(watchStore)
                .onAppear {
                    showYtDlpAlert = !YtDlpBridge.checkInstalled()
                }
                .alert("yt-dlp Required for Playback", isPresented: $showYtDlpAlert) {
                    Button("OK") {}
                } message: {
                    Text("Install yt-dlp to watch videos:\n\nbrew install yt-dlp\n\nYou can browse content without it.")
                }
        }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(watchStore)
        }
    }
}
