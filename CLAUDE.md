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

# Run a single test (Swift Testing, not XCTest — note the required parentheses/quoting)
xcodebuild -project drift.xcodeproj -scheme drift -configuration Debug test \
  -only-testing:"driftTests/AppSettingsTests/requestTimeoutRoundTrips()"

# Run a single suite
xcodebuild -project drift.xcodeproj -scheme drift -configuration Debug test \
  -only-testing:driftTests/AppSettingsTests
```

Tests use **Swift Testing** (`@Test`, `#expect`), not XCTest — follow that convention (`import Testing`, `struct` test types) rather than `XCTestCase`/`XCTAssert` when adding new test files.

**Linter:** SwiftLint is configured via `.swiftlint.yml`. Run with:
```bash
swiftlint --strict
```

**CI:** GitHub Actions workflow at `.github/workflows/ci.yml` runs build + test on push/PR.

New `.swift` files under `drift/` are picked up automatically — the project uses Xcode's file-system-synchronized groups, not explicit `project.pbxproj` file references.

## Architecture

macOS-only SwiftUI app. Zero third-party Swift packages. Targets macOS 26.5, Swift 5.

**Data flow:**
1. Views read from `@Environment(\.apiClient)` (`InvidiousAPIProtocol`) for remote data and `@Environment(SubscriptionStore.self)` / `@Environment(WatchStore.self)` for local state.
2. `InvidiousAPIClient.fetchData(endpoint:)` ranks candidate instances via `InstanceHealthStore` (per-instance, per-endpoint-group circuit breaker), races the top tier concurrently via `withThrowingTaskGroup`, and falls back to the remaining candidates only if that tier fully fails. `fetch<T>` layers cache + decode on top; `fetchRaw` returns bare `Data`. The actor-based `APICache` sits in front (in-memory + disk, TTL per endpoint).
3. Video streams come from `YtDlpBridge.streamURL(for:)` (subprocess) with HLS/Invidious direct URL as fallback.
4. `AppSettings.shared` is a singleton `@Observable` class that persists to `UserDefaults` on every write. It's intentionally a singleton so `InvidiousAPIClient` and `YtDlpBridge` (both static/not in the SwiftUI env) can read it without environment plumbing. Because it's read from background contexts (`YtDlpBridge`'s `nonisolated` subprocess helpers, `InvidiousAPIClient.instances`, `SponsorBlock`, `CaptionLoader`) as well as written from MainActor SwiftUI bindings, storage is an `OSAllocatedUnfairLock`-guarded struct rather than plain stored properties — each public property is a computed `get`/`set` pair that locks around the shared storage and manually calls `access(keyPath:)`/`withMutation(keyPath:)` so `@Observable` tracking still fires. Follow this pattern (not plain `@Observable var ... { didSet }`) for any new setting.
5. `InvidiousAPIClient.shared` is the one instance the app uses (wired up in `driftApp.swift` and as the `\.apiClient` environment key's default). Don't construct a second `InvidiousAPIClient()` — it would spin up its own `APICache`/`InstanceDirectory` state disconnected from the shared one.

**Key patterns:**

_Adding an API endpoint:_
1. Add a case to `APIEndpoint` in `API/APIEndpoint.swift` — implement `path`, `queryItems`, `defaultTTL`, `healthGroup` (which circuit-breaker bucket this endpoint belongs to), and `expectsJSON` (false only for raw non-JSON responses like VTT captions or XML annotations).
2. Add the method to `InvidiousAPIProtocol` in `API/InvidiousAPIProtocol.swift`.
3. Implement it in `InvidiousAPIClient` (call `fetch(endpoint:)`).
4. Add a stub to `MockInvidiousAPIClient`.

_Model decoding:_ All `init(from:)` use `(try c.decodeIfPresent(T.self, forKey: .key)) ?? default` for non-optional stored properties (propagates type-mismatch errors, tolerates missing keys). Truly `Optional` stored properties use `try? c.decodeIfPresent` (nil on any failure). Do not add the outer `try?` to non-optional fields.

_Navigation:_ `NavDestination` enum drives `NavigationStack` in `ContentView`. Push `.channel(id)`, or `.video(id:preview:)` where `preview: VideoPreview?` carries the title/author/authorId already known from wherever the user clicked (search result, feed card, related video, continue-watching entry). `VideoView` renders that preview immediately instead of waiting on the network, and falls back to it (with a lightweight inline error) if the full metadata fetch fails.

_Mini-player:_ `MiniPlayerState.shared` singleton holds the `AVPlayer` when the user navigates away from a playing video. `VideoView.cleanup()` hands off to it (transferring all active AVPlayer time observers); `VideoView.loadAll()` reclaims it if the same video is reopened.

_AppSettings defaults:_ All default values live in the private `Default` enum inside `AppSettings`. Use `Default.xxx` in both property declarations and `resetToDefaults()` — never hardcode the same value in two places.

## Instance Health, Discovery & Fallback

Public Invidious instances are unreliable in two distinct ways, and the architecture is built around both:

1. **Whole-instance death.** Instances disappear, get misconfigured, or go dark at the TLS layer entirely. `InstanceDirectory` (in `API/InstanceHealth.swift`) discovers the current live instance list from `api.invidious.io/instances.json` (cached, refreshed every 6h), filtering out overlay-network-only hosts (Yggdrasil/Tor/I2P/Lokinet name components — these sometimes resolve over normal DNS to addresses plain internet routing can never reach). A small hardcoded seed (currently `invidious.flokinet.to`, `yewtu.be`, etc., ordered by observed reliability) is always included as a fallback if the directory fetch fails.
2. **Per-endpoint blocking.** Many surviving instances deliberately 403/401 specific endpoint families (`/videos/*`, `/channels/*`, `/search*`) to deter scraping while leaving others (`/comments`, `/stats`) open. `InstanceHealthStore` tracks success/failure/latency **per (instance, `APIEndpoint.healthGroup`)** pair, not per-instance globally — so an instance blocked for `videos` can still be preferred for `comments`. Repeated failures open a circuit breaker with exponential backoff (30s → up to 600s) for that specific group; a 200 response is only counted as success if the body actually looks like JSON (`Self.looksLikeJSON`) — instances sometimes return anti-bot/CAPTCHA HTML challenge pages with HTTP 200, which would otherwise be misread as healthy.

Because `/videos` and `/channels` are the most commonly blocked groups, `InvidiousAPIClient.video(id:)` and `.channel(id:)` race the Invidious fetch against a `YtDlpBridge` extraction (`videoDetail(for:)` / `channelDetail(for:)`) via `withTaskGroup`, taking whichever succeeds first. `comments(videoId:)` does the same. If you add a new endpoint that turns out to be commonly blocked, follow this race pattern rather than adding a bare Invidious-only call.

Per-attempt timeouts are enforced with an explicit `Task.sleep` race (`InvidiousAPIClient.dataWithDeadline`) rather than relying on `URLRequest.timeoutInterval` alone — that property is an idle/no-data timeout, not a hard deadline, and a slow-but-still-responding instance can blow past the configured budget.

## Logging

`DriftLog` (in `API/DriftLog.swift`) mirrors every log line to both OSLog (`Logger`, for Console.app / `log show`) and a plain-text file at `~/Library/Application Support/drift/drift.log` (rotates at 10MB). The file sink exists because OSLog `.debug`/`.info` levels aren't reliably persisted by the system and are awkward to pull out for sharing/debugging — read that file directly rather than asking the user to reproduce and paste terminal output. Use `DriftLog.api`, `.ytdlp`, `.health`, or `.cache` rather than ad-hoc `Logger` instances.

## AVPlayer Observer Rules

AVPlayer observers in `VideoView` are stored as `Any?` state vars (`positionObserver`, `sponsorObserver`, `loopObserver`). Three invariants must hold:

1. **Removal:** `removeObservers()` must call `player.removeTimeObserver(obs)` for time observers and `NotificationCenter.default.removeObserver(obs)` for notification observers.
2. **Mini-player handoff:** When handing off to `MiniPlayerState.shared`, observers are transferred via the `timeObservers`/`ncObservers` arrays — `MiniPlayerState.reclaim()` removes them before returning the player to a new `VideoView`.
3. **MPRemoteCommandCenter:** `setupRemoteCommands()` adds handlers with `addTarget`; `cleanup()` must call `removeTarget(nil)` on every command that was registered. Handlers accumulate if not removed.

## Reactive AVPlayer Properties

`AVPlayer.rate`, `currentTime()`, and `timeControlStatus` are **not** `@Observable`. SwiftUI will not re-render when they change. To read them reactively, wrap the view in `TimelineView(.periodic(from: .now, by: 0.25)) { _ in ... }` — this is the pattern used by `CaptionOverlayView` and `StatsOverlayView`.

Do not use `addPeriodicTimeObserver` with an empty closure as a SwiftUI re-render trigger — it does nothing because the observer callback cannot mutate struct `@State` vars.

## Structured Concurrency in VideoView

`loadMeta()` uses `async let` to fan out parallel network calls (SponsorBlock segments, chapters) alongside the primary video fetch. Do not replace these with bare `Task { }` — unstructured tasks are not cancelled when the view disappears and cannot write back to struct `@State` safely.

Two intentional exceptions:
- The channel fetch (`Task { channel = try? await api.channel(id: v.authorId) }`) is a bare `Task` because it's purely supplementary (fills in subscriber count / banner after the video's own `authorId`/`author` are already showing) — losing it to cancellation is harmless.
- Comments are **not** fetched in `loadMeta()` at all. They load lazily, only when the user taps "Show Comments" in `commentsSection` (via `reloadComments()`), both to avoid an unnecessary network/yt-dlp round trip for videos the user never scrolls to, and to reduce concurrent yt-dlp process contention on video load.

## WatchStore Access

In view code (async methods, body, modifiers): use `watchStore` from `@Environment(WatchStore.self)`.

In AVPlayer periodic time observer closures: use `WatchStore.shared` directly. These closures are synchronous callbacks that cannot capture SwiftUI struct properties by reference; the singleton is the only option and is the same object as the environment-injected instance.

## YtDlpBridge

All `YtDlpBridge` methods are `nonisolated` because they spawn `Process` objects. `executablePath` runs a synchronous `/usr/bin/which` subprocess — never call it on the main thread. Use `Task.detached` or an async context. `streamURL(for:)` is async and safe to call from any context.

**Critical: never read a subprocess pipe only in `terminationHandler`.** macOS pipes have a ~64KB kernel buffer. If a subprocess writes more than that (e.g. `--dump-json` output, which runs 600KB+) and nothing drains the pipe while it runs, the child blocks on `write()` once the buffer fills and never terminates — `terminationHandler` never fires because it's waiting for a process exit that's waiting for a reader. This is a real, previously-shipped bug in this codebase (confirmed by reproduction: the old pattern deadlocked until force-killed, having received exactly 65,536 bytes). All process invocations go through the shared `runProcess(executable:arguments:timeout:)` helper, which drains stdout/stderr continuously via `PipeAccumulator` (a `readabilityHandler`-based accumulator) as data arrives, with a final non-blocking safety drain after the process exits. Any new subprocess-invoking code must use `runProcess`, not raw `Process` + `Pipe` + `readDataToEndOfFile()`.

`videoDetail(for:)` and `chapters(for:)` both need a full `--dump-json` dump for the same video; `YtDlpDumpCache` (actor, single-flight `Task` cache keyed by video ID) ensures concurrent calls for the same video share one subprocess invocation instead of spawning two — each caller parses out only the keys it needs from the shared raw `Data`.

`downloadVideo(videoId:formatId:destinationDirectory:)` gets the exact final saved file path via `--print after_move:filepath` rather than parsing `[download]` progress lines — yt-dlp keeps that print output on stdout separate from progress (which goes to stderr), so stdout is always exactly one clean path.

## Captions Pipeline

1. `VideoDetail.captions: [Caption]` — list of available tracks from the Invidious API video response. The yt-dlp fallback (`VideoDetail.init(from json:)`) parses `subtitles` and `automatic_captions` from yt-dlp JSON into the same `Caption` type.
2. `api.captionWebVTT(id:label:)` fetches the raw VTT text; for yt-dlp-sourced captions, `VideoView` falls back to fetching the caption's `url` directly.
3. `VTTParser.parse(_:)` in `Models/VTT.swift` converts the raw VTT string to `[VTTCue]`.
4. `CaptionOverlayView(cues:currentTime:)` finds the active cue and renders it. `currentTime` must come from a `TimelineView(.periodic(...))` parent — `CaptionOverlayView` does not poll the player itself.

## Chapters

Chapters come from `YtDlpBridge.chapters(for:)`, **not** the Invidious API, sharing its underlying `--dump-json` call with `videoDetail(for:)` via `YtDlpDumpCache` (see YtDlpBridge above). They are fetched in `loadMeta()` as an `async let` call alongside other parallel network requests. `VideoChaptersView(chapters:currentChapter:duration:onSeek:)` renders them as a horizontal scrollable chip list. `currentChapter` is computed in `VideoView` with `chapters.last(where: { ch.startTime <= pos && ch.endTime > pos })`.

## Storyboard Thumbnails

`VideoDetail.storyboards: [Storyboard]` is populated from the Invidious API video response (not available from yt-dlp — the fallback `VideoDetail.init(from json:)` leaves it empty). On scrubber hover, `VideoView` shows `StoryboardThumbnailView(storyboards:time:videoDuration:)`. `Storyboard.framePosition(at:)` computes the (sheet, row, col) for a given playback time; `Storyboard.sheetURL(index:)` resolves the sprite-sheet URL by substituting `$M` in `templateUrl`.

## Download & Now Playing Integration

`DownloadEngine.start(videoId:formatId:)` (in `Models/DownloadEngine.swift`) is a thin wrapper over `YtDlpBridge.downloadVideo(videoId:formatId:destinationDirectory:)`, saving to `.downloadsDirectory` (falling back to the temp directory). `DownloadState` (`idle`/`downloading`/`done(URL)`/`failed(String)`) drives the download UI in `VideoView`/`MetaSectionView`.

`MediaCenter` (in `Views/MediaCenterBridge.swift`) bridges playback to macOS's Now Playing widget and media keys: `updateNowPlaying(video:player:)` sets `MPNowPlayingInfoCenter` metadata (fetching artwork async, then re-checking the title still matches before applying it — avoids a slow artwork fetch clobbering a newer video's info), and `setupRemoteCommands(controller:)`/`clearRemoteCommands()` wire/unwire `MPRemoteCommandCenter` targets to a `PlayerController` (see AVPlayer Observer Rules above — these must be paired with `cleanup()`).

## SwiftLint Conventions

`.swiftlint.yml` enforces a **zero-comments policy** repo-wide: the `comment_convention` custom rule flags any `//` comment (including `///` doc comments), and `--strict` treats it as an error. `// MARK:` section headers are explicitly exempted (existing ones and new ones both fine) — everything else, don't add explanatory comments, including to new code; if something needs explaining, make the code itself clearer instead.

Also enforced: no force-unwrapping/force-cast/force-try anywhere (`force_unwrapping`, `force_cast`, `force_try`, plus the custom `no_force_optionals` regex rule) — use `guard let`/`??` fallbacks instead, even for values that "can't actually be nil."

## Entitlements / Sandbox

App Sandbox is **disabled** (`ENABLE_APP_SANDBOX = NO`) so `Process` can exec `yt-dlp`. The only active entitlement is `com.apple.security.network.client`. Do not re-enable sandboxing without rethinking `YtDlpBridge`.
