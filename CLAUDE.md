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
2. `InvidiousAPIClient` fires concurrent `URLRequest`s to all configured Invidious instances via `withThrowingTaskGroup` in `fetchData(endpoint:)`. `fetch<T>` layers cache + decode on top; `fetchRaw` returns bare `Data`. The actor-based `APICache` sits in front (in-memory + disk, TTL per endpoint).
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

_Mini-player:_ `MiniPlayerState.shared` singleton holds the `AVPlayer` when the user navigates away from a playing video. `VideoView.cleanup()` hands off to it (transferring all active AVPlayer time observers); `VideoView.loadAll()` reclaims it if the same video is reopened.

_AppSettings defaults:_ All default values live in the private `Default` enum inside `AppSettings`. Use `Default.xxx` in both property declarations and `resetToDefaults()` — never hardcode the same value in two places.

## AVPlayer Observer Rules

AVPlayer observers in `VideoView` are stored as `Any?` state vars (`positionObserver`, `sponsorObserver`, `loopObserver`). Three invariants must hold:

1. **Removal:** `removeObservers()` must call `player.removeTimeObserver(obs)` for time observers and `NotificationCenter.default.removeObserver(obs)` for notification observers.
2. **Mini-player handoff:** When handing off to `MiniPlayerState.shared`, observers are transferred via the `timeObservers`/`ncObservers` arrays — `MiniPlayerState.reclaim()` removes them before returning the player to a new `VideoView`.
3. **MPRemoteCommandCenter:** `setupRemoteCommands()` adds handlers with `addTarget`; `cleanup()` must call `removeTarget(nil)` on every command that was registered. Handlers accumulate if not removed.

## Reactive AVPlayer Properties

`AVPlayer.rate`, `currentTime()`, and `timeControlStatus` are **not** `@Observable`. SwiftUI will not re-render when they change. To read them reactively, wrap the view in `TimelineView(.periodic(from: .now, by: 0.25)) { _ in ... }` — this is the pattern used by `CaptionOverlayView` and `StatsOverlayView`.

Do not use `addPeriodicTimeObserver` with an empty closure as a SwiftUI re-render trigger — it does nothing because the observer callback cannot mutate struct `@State` vars.

## Structured Concurrency in VideoView

`loadMeta()` uses `async let` to fan out parallel network calls (channel, comments, SponsorBlock, chapters/captions) after the primary video fetch. Do not replace these with bare `Task { }` — unstructured tasks are not cancelled when the view disappears and cannot write back to struct `@State` safely.

## WatchStore Access

In view code (async methods, body, modifiers): use `watchStore` from `@Environment(WatchStore.self)`.

In AVPlayer periodic time observer closures: use `WatchStore.shared` directly. These closures are synchronous callbacks that cannot capture SwiftUI struct properties by reference; the singleton is the only option and is the same object as the environment-injected instance.

## YtDlpBridge

All `YtDlpBridge` methods are `nonisolated` because they spawn `Process` objects. `executablePath` runs a synchronous `/usr/bin/which` subprocess — never call it on the main thread. Use `Task.detached` or an async context. `streamURL(for:)` is async and safe to call from any context.

## Captions Pipeline

1. `VideoDetail.captions: [Caption]` — list of available tracks from the Invidious API video response. The yt-dlp fallback (`VideoDetail.init(from json:)`) parses `subtitles` and `automatic_captions` from yt-dlp JSON into the same `Caption` type.
2. `api.captionWebVTT(id:label:)` fetches the raw VTT text; for yt-dlp-sourced captions, `VideoView` falls back to fetching the caption's `url` directly.
3. `VTTParser.parse(_:)` in `Models/VTT.swift` converts the raw VTT string to `[VTTCue]`.
4. `CaptionOverlayView(cues:currentTime:)` finds the active cue and renders it. `currentTime` must come from a `TimelineView(.periodic(...))` parent — `CaptionOverlayView` does not poll the player itself.

## Chapters

Chapters come from `YtDlpBridge.chapters(for:)`, **not** the Invidious API. They are fetched in `loadMeta()` as an `async let` call alongside other parallel network requests. `VideoChaptersView(chapters:currentChapter:duration:onSeek:)` renders them as a horizontal scrollable chip list. `currentChapter` is computed in `VideoView` with `chapters.last(where: { ch.startTime <= pos && ch.endTime > pos })`.

## Storyboard Thumbnails

`VideoDetail.storyboards: [Storyboard]` is populated from the Invidious API video response (not available from yt-dlp — the fallback `VideoDetail.init(from json:)` leaves it empty). On scrubber hover, `VideoView` shows `StoryboardThumbnailView(storyboards:time:videoDuration:)`. `Storyboard.framePosition(at:)` computes the (sheet, row, col) for a given playback time; `Storyboard.sheetURL(index:)` resolves the sprite-sheet URL by substituting `$M` in `templateUrl`.

## Entitlements / Sandbox

App Sandbox is **disabled** (`ENABLE_APP_SANDBOX = NO`) so `Process` can exec `yt-dlp`. The only active entitlement is `com.apple.security.network.client`. Do not re-enable sandboxing without rethinking `YtDlpBridge`.
