# Drift

A native macOS SwiftUI client for YouTube that never talks to Google directly. Metadata and browsing go through the privacy-respecting [Invidious](https://docs.invidious.io) API; the actual video stream is resolved through a `yt-dlp` subprocess bridge, with an Invidious direct-URL/HLS fallback. Zero third-party Swift packages.

## Architecture

`InvidiousAPIClient` fires concurrent requests across multiple configured Invidious instances (`withThrowingTaskGroup`), since public instances go down or rate-limit unpredictably — relying on one would make the app as unreliable as its least stable instance. An actor-based `APICache` sits in front, caching both in-memory and to disk with a per-endpoint TTL. Everything is built behind an `InvidiousAPIProtocol`, so a `MockInvidiousAPIClient` can drive SwiftUI previews and tests without hitting the network.

Video playback resolves through `YtDlpBridge` (subprocess-based stream URL extraction) with an Invidious direct-URL/HLS fallback, decoupling playback from any single upstream source.

## AVPlayer correctness

Drift has a persistent mini-player that survives navigation, so `AVPlayer` observer lifecycles — time observers, notification observers, `MPRemoteCommandCenter` handlers — are tracked and torn down explicitly on both view disappearance and mini-player reclaim, preventing observer/handler accumulation across repeated navigation.

None of `AVPlayer.rate`, `currentTime()`, or `timeControlStatus` are `@Observable`, and periodic time-observer closures can't safely mutate SwiftUI `@State` — so those are surfaced reactively via `TimelineView(.periodic)` instead.

## Structured concurrency

Parallel per-video metadata requests (channel, comments, SponsorBlock segments, chapters/captions) fan out with `async let` rather than unstructured `Task { }`, so in-flight work is properly cancelled when a user navigates away mid-load.

## Requirements

- macOS 14+
- `yt-dlp` installed and on `PATH`
- Xcode 15+

## Built with

- Swift + SwiftUI — zero third-party packages
- Invidious API — privacy-respecting metadata and browsing
- `yt-dlp` — subprocess-based stream extraction
- `AVPlayer` — playback, persistent mini-player
- Actor-based caching (in-memory + disk)
- SwiftLint, GitHub Actions CI

## Key decisions

- **Zero third-party Swift packages** — forcing every piece (networking, caching, subprocess management) to be hand-written keeps the dependency surface at exactly zero
- **Multi-instance concurrent fetching for both metadata and playback** — a privacy-respecting API that depends on public, volunteer-run instances needs redundancy built in from the start
- **`async let` over unstructured tasks for parallel fetches** — structured concurrency ties the lifetime of fanned-out requests to the enclosing scope, so navigating away actually cancels in-flight work
- **`TimelineView(.periodic)` for non-Observable `AVPlayer` state** — the correct way to reactively read player properties that don't support Combine or `@Observable` directly
