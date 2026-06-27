# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

This is a pure Xcode project (no SPM, no CocoaPods). Open `drift.xcodeproj` in Xcode and press ⌘R, or:

```bash
# Full development toolchain requires Xcode (not just Command Line Tools)
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -project drift.xcodeproj -scheme drift -configuration Debug build
```

**Runtime dependency:** yt-dlp must be installed for video playback. Metadata browsing works without it.
```bash
brew install yt-dlp
```

```bash
# Run tests
xcodebuild -project drift.xcodeproj -scheme drift -configuration Debug test
```

**Linter:** SwiftLint is configured via `.swiftlint.yml`. Run with:
```bash
swiftlint --strict
```

**CI:** GitHub Actions workflow at `.github/workflows/ci.yml` runs build + test on push/PR.

## Architecture

macOS-only SwiftUI app. Zero third-party Swift packages. Targets macOS 26.5, Swift 5.

**Data flow:**
1. Views read from `@Environment(\.apiClient)` (`InvidiousAPIProtocol`) for remote data and `@Environment(SubscriptionStore.self)` / `@Environment(WatchStore.self)` for local state.
2. `InvidiousAPIClient` fires concurrent `URLRequest`s to all configured Invidious instances via `withThrowingTaskGroup`, returns the first successful decode, and cancels the rest. The actor-based `APICache` sits in front (in-memory + disk, TTL per endpoint).
3. Video streams come from `YtDlpBridge.streamURL(for:)` (subprocess) with HLS/Invidious direct URL as fallback.
4. `AppSettings.shared` is a singleton `@Observable` class that reads/writes directly to `UserDefaults` via `didSet`. It's intentionally a singleton so `InvidiousAPIClient` and `YtDlpBridge` (both static/not in the SwiftUI env) can read it without environment plumbing.

**Key patterns:**

_Adding an API endpoint:_
1. Add a case to `APIEndpoint` in `API/APIEndpoint.swift` — implement `path`, `queryItems`, `defaultTTL`.
2. Add the method to `InvidiousAPIProtocol` in `API/InvidiousAPIProtocol.swift`.
3. Implement it in `InvidiousAPIClient` (call `fetch(endpoint:)`).
4. Add a stub to `MockInvidiousAPIClient`.

_Model decoding:_ All `init(from:)` use `(try c.decodeIfPresent(T.self, forKey: .key)) ?? default` for non-optional stored properties (propagates type-mismatch errors, tolerates missing keys). Truly `Optional` stored properties use `try? c.decodeIfPresent` (nil on any failure). Do not add the outer `try?` to non-optional fields.

_Navigation:_ `NavDestination` enum drives `NavigationStack` in `ContentView`. Push `.video(id)` or `.channel(id)` onto `navPath`.

_Mini-player:_ `MiniPlayerState.shared` singleton holds the `AVPlayer` when the user navigates away from a playing video. `VideoView.cleanup()` hands off to it; `VideoView.loadAll()` reclaims it if the same video is reopened.

## Entitlements / Sandbox

App Sandbox is **disabled** (`ENABLE_APP_SANDBOX = NO`) so `Process` can exec `yt-dlp`. The only active entitlement is `com.apple.security.network.client`. Do not re-enable sandboxing without rethinking `YtDlpBridge`.
