import SwiftUI
import AVKit

// MARK: - Player controller (bridges VideoView state into menu Commands)

final class PlayerController {
    weak var player: AVPlayer?
    var videoId: String = ""
    var playbackRate: Float = 1.0

    func togglePlayPause() {
        guard let p = player else { return }
        p.timeControlStatus == .paused ? (p.rate = playbackRate) : p.pause()
    }

    func seek(by seconds: Double) {
        guard let p = player else { return }
        let t = max(0, p.currentTime().seconds + seconds)
        p.seek(to: CMTime(seconds: t, preferredTimescale: 600))
    }

    func toggleMute() { player?.isMuted.toggle() }

    func copyLink() {
        guard !videoId.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://youtu.be/\(videoId)", forType: .string)
    }

    func enterFullScreen() { NSApp.keyWindow?.toggleFullScreen(nil) }
}

private struct PlayerControllerKey: FocusedValueKey {
    typealias Value = PlayerController
}

extension FocusedValues {
    var playerController: PlayerController? {
        get { self[PlayerControllerKey.self] }
        set { self[PlayerControllerKey.self] = newValue }
    }
}

// MARK: - VideoView

struct VideoView: View {
    let videoId: String
    @Environment(SubscriptionStore.self) private var store
    @Environment(WatchStore.self) private var watchStore
    @Environment(\.apiClient) private var api

    // Player
    @State private var player: AVPlayer?
    @State private var streamError: String?
    @State private var isLoadingStream = true
    @State private var playbackRate: Float = 1.0
    @State private var isLooping = false
    @State private var sponsorObserver: Any?
    @State private var loopObserver: Any?
    @State private var positionObserver: Any?

    // Metadata
    @State private var video: VideoDetail?
    @State private var channel: ChannelDetail?
    @State private var isLoadingMeta = true
    @State private var videoLoadError: String?

    // Comments
    @State private var comments: [Comment] = []
    @State private var continuation: String?
    @State private var commentSort: CommentSort = .top
    @State private var isLoadingComments = true
    @State private var isLoadingMoreComments = false

    // SponsorBlock
    @State private var sponsorSegments: [SponsorSegment] = []

    // UI
    @State private var descriptionExpanded = false
    @State private var resumedFrom: Double?

    // Commands bridge
    @State private var controller = PlayerController()

    private let speeds: [Float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        VStack(spacing: 0) {
            playerPane
            Divider()
            scrollContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(video?.title ?? "")
        .navigationSubtitle(video?.author ?? "")
        .toolbar { toolbarContent }
        .task { await loadAll() }
        .onChange(of: commentSort) { Task { await reloadComments() } }
        .onChange(of: playbackRate) {
            controller.playbackRate = playbackRate
            guard let p = player, p.timeControlStatus != .paused else { return }
            p.rate = playbackRate
        }
        .onDisappear { cleanup() }
        .focusedSceneValue(\.playerController, controller)
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                metaSection
                Divider().padding(.vertical, 8)
                commentsSection
                relatedWrapper
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var relatedWrapper: some View {
        if let rec = video?.recommendedVideos, !rec.isEmpty {
            Divider().padding(.vertical, 8)
            relatedSection(rec)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            Button {
                if watchStore.isInWatchLater(videoId) {
                    watchStore.removeFromWatchLater(videoId)
                } else if let v = video {
                    watchStore.addToWatchLater(v.asVideoObject)
                }
            } label: {
                Label(
                    watchStore.isInWatchLater(videoId) ? "Remove from Watch Later" : "Watch Later",
                    systemImage: watchStore.isInWatchLater(videoId) ? "bookmark.fill" : "bookmark"
                )
            }
            .disabled(video == nil)
            .help(watchStore.isInWatchLater(videoId) ? "Remove from Watch Later" : "Save to Watch Later")
        }

        ToolbarItem(placement: .automatic) {
            Button {
                controller.copyLink()
            } label: {
                Label("Copy Link", systemImage: "link")
            }
            .help("Copy YouTube link  ⌘⇧L")
        }
    }

    // MARK: - Player

    private var playerPane: some View {
        ZStack {
            Color.black
            if let player {
                NativeVideoPlayer(player: player, controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isLoadingStream {
                ZStack {
                    AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")!) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill().clipped().blur(radius: 16)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 10) {
                        ProgressView().tint(.white).scaleEffect(1.4)
                        if let v = video {
                            Text(v.title).font(.caption).foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1).frame(maxWidth: 280)
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "play.slash").font(.system(size: 40)).foregroundStyle(.white.opacity(0.7))
                    Text(streamError ?? "Playback failed")
                        .foregroundStyle(.white.opacity(0.8)).font(.callout)
                        .multilineTextAlignment(.center).frame(maxWidth: 300)
                    Link("Open on YouTube", destination: URL(string: "https://youtu.be/\(videoId)")!)
                        .font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16/9, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            if video?.liveNow == true {
                Text("LIVE")
                    .font(.caption.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                    .padding(10)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let t = resumedFrom {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("Resumed from \(formatDuration(Int(t)))")
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: resumedFrom != nil)
    }

    // MARK: - Meta

    private var metaSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isLoadingMeta {
                HStack {
                    ProgressView()
                    Text("Loading…").foregroundStyle(.secondary).font(.callout)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            } else if let video {
                // Title
                Text(video.title)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal).padding(.top, 12).padding(.bottom, 10)

                // Channel row
                HStack(spacing: 10) {
                    NavigationLink(value: NavDestination.channel(video.authorId)) {
                        HStack(spacing: 10) {
                            AsyncImage(url: channel?.thumbnailURL ?? video.authorThumbnailURL) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFill()
                                } else {
                                    Image(systemName: "person.circle.fill")
                                        .font(.title2).foregroundStyle(.quaternary)
                                }
                            }
                            .frame(width: 36, height: 36).clipShape(Circle())

                            VStack(alignment: .leading, spacing: 1) {
                                Text(video.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                                if let sub = channel?.subCountText, !sub.isEmpty {
                                    Text(sub).font(.caption).foregroundStyle(.secondary)
                                } else if !video.subCountText.isEmpty {
                                    Text(video.subCountText).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    let thumbStr = (channel?.thumbnailURL ?? video.authorThumbnailURL)?.absoluteString ?? ""
                    if store.isSubscribed(video.authorId) {
                        Button("Subscribed") {
                            withAnimation { store.toggle(id: video.authorId, name: video.author, thumbnailURL: thumbStr) }
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    } else {
                        Button("Subscribe") {
                            withAnimation { store.toggle(id: video.authorId, name: video.author, thumbnailURL: thumbStr) }
                        }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                .padding(.horizontal)

                // Stats
                let meta = [video.formattedViewCount(), video.publishedText,
                            video.likeCount > 0 ? formatCount(video.likeCount) + " likes" : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal).padding(.top, 6)
                }

                // Playback controls
                playbackControlsRow.padding(.top, 8)

                // Description
                if !video.description.isEmpty {
                    DisclosureGroup(isExpanded: $descriptionExpanded) {
                        Text(video.description)
                            .font(.callout).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 6)
                    } label: {
                        Text("Description").font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                }

                // Music credits
                if !video.musicTracks.isEmpty {
                    Divider().padding(.horizontal)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Music", systemImage: "music.note").font(.subheadline.weight(.semibold))
                        ForEach(video.musicTracks.indices, id: \.self) { i in
                            let t = video.musicTracks[i]
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.song.isEmpty ? t.artist : t.song)
                                    .font(.caption.weight(.medium)).lineLimit(1)
                                let detail = [t.song.isEmpty ? "" : t.artist, t.album]
                                    .filter { !$0.isEmpty }.joined(separator: " · ")
                                if !detail.isEmpty {
                                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Could not reach any Invidious instance", systemImage: "wifi.exclamationmark")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    if let err = videoLoadError {
                        Text(err).foregroundStyle(.tertiary).font(.caption)
                    }
                    HStack(spacing: 12) {
                        Button("Retry") { Task { await loadAll() } }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                        Text("or set a working instance in Settings")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var playbackControlsRow: some View {
        HStack(spacing: 0) {
            Image(systemName: "speedometer")
                .font(.caption2).foregroundStyle(.secondary).padding(.leading)
            Picker("Speed", selection: $playbackRate) {
                ForEach(speeds, id: \.self) { s in Text(speedLabel(s)).tag(s) }
            }
            .pickerStyle(.menu).labelsHidden().frame(width: 100).disabled(player == nil)

            Divider().frame(height: 14).padding(.horizontal, 8)

            Button {
                isLooping.toggle()
                applyLoop()
            } label: {
                Label("Loop", systemImage: isLooping ? "repeat.1" : "repeat")
                    .font(.caption)
                    .foregroundStyle(isLooping ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(isLooping ? "Loop: on" : "Loop: off")

            Spacer()
        }
        .padding(.vertical, 8)
        .background(.secondary.opacity(0.06))
    }

    // MARK: - Related

    private func relatedSection(_ videos: [VideoObject]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Related").font(.subheadline.weight(.semibold))
                .padding(.horizontal).padding(.top, 4).padding(.bottom, 8)
            ForEach(videos.prefix(15)) { v in
                NavigationLink(value: NavDestination.video(v.videoId)) {
                    VideoListRow(video: v)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Comments

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Comments").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Sort", selection: $commentSort) {
                    ForEach(CommentSort.allCases, id: \.self) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .frame(width: 130)
                .disabled(isLoadingComments)
                .opacity(comments.isEmpty && !isLoadingComments ? 0 : 1)
            }
            .padding(.horizontal).padding(.vertical, 10)

            if isLoadingComments {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if comments.isEmpty {
                Text("No comments.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding()
            } else {
                ForEach(comments) { comment in
                    CommentRow(comment: comment).padding(.horizontal)
                    Divider().padding(.leading, 52)
                }
                if let cont = continuation {
                    ProgressView()
                        .frame(maxWidth: .infinity).padding()
                        .id(cont)
                        .onAppear {
                            guard !isLoadingMoreComments else { return }
                            Task { await loadMoreComments(cont) }
                        }
                }
            }
        }
    }

    // MARK: - Helpers

    private func speedLabel(_ s: Float) -> String {
        switch s {
        case 0.25: return "0.25×"
        case 0.5:  return "0.5×"
        case 0.75: return "0.75×"
        case 1.0:  return "1× Normal"
        case 1.25: return "1.25×"
        case 1.5:  return "1.5×"
        case 1.75: return "1.75×"
        case 2.0:  return "2×"
        default:   return "\(s)×"
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    private func applyLoop() {
        guard let player else { return }
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }
        guard isLooping else { return }
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem, queue: .main
        ) { [weak player] _ in
            player?.seek(to: .zero)
            player?.play()
        }
    }

    // MARK: - Data loading

    private func loadAll() async {
        isLoadingMeta = true
        isLoadingComments = true
        WatchStore.shared.trackIfNeeded(videoId: videoId)

        if MiniPlayerState.shared.videoId == videoId, let p = MiniPlayerState.shared.reclaim() {
            player = p
            controller.player = p
            controller.videoId = videoId
            controller.playbackRate = playbackRate
            isLoadingStream = false
            await loadMeta()
            wireSponsorBlock(player: p)
            wirePositionSaving(player: p)
            applyLoop()
            return
        } else if MiniPlayerState.shared.player != nil {
            MiniPlayerState.shared.deactivate()
        }

        isLoadingStream = true
        await loadMeta()

        do {
            let url = try await streamURL()
            let p = makePlayer(url: url)
            player = p
            playbackRate = AppSettings.shared.defaultPlaybackSpeed
            isLooping = AppSettings.shared.loopVideos
            wireSponsorBlock(player: p)
            applyLoop()
            wirePositionSaving(player: p)

            controller.player = p
            controller.videoId = videoId
            controller.playbackRate = playbackRate

            let saved = AppSettings.shared.resumePlayback ? (WatchStore.shared.progress(for: videoId) ?? 0) : 0
            let dur = Double(video?.lengthSeconds ?? 0)
            if saved > 15, dur == 0 || saved < dur - 30 {
                await p.seek(to: CMTime(seconds: saved, preferredTimescale: 600))
                withAnimation { resumedFrom = saved }
                Task {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation(.easeOut) { resumedFrom = nil }
                }
            }

            p.rate = AppSettings.shared.autoPlay ? playbackRate : 0
            streamError = nil
        } catch {
            streamError = error.localizedDescription
        }
        isLoadingStream = false
    }

    private func makePlayer(url: URL) -> AVPlayer {
        let headers = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                       "Referer": "https://www.youtube.com/"]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        return AVPlayer(playerItem: AVPlayerItem(asset: asset))
    }

    private func streamURL() async throws -> URL {
        if let url = try? await YtDlpBridge.streamURL(for: videoId) { return url }
        if let u = video?.hlsUrl, let url = URL(string: u), url.scheme != nil { return url }
        for fs in video?.formatStreams ?? [] {
            if let url = URL(string: fs.url), url.scheme != nil { return url }
        }
        for af in video?.adaptiveFormats ?? [] {
            if af.type.hasPrefix("video/"), let url = URL(string: af.url), url.scheme != nil { return url }
        }
        for base in api.instances {
            let baseURL = base.hasSuffix("/") ? String(base.dropLast()) : base
            guard let url = URL(string: "\(baseURL)/latestversion?id=\(videoId)") else { continue }
            var req = URLRequest(url: url, timeoutInterval: 5)
            req.httpMethod = "HEAD"
            if let (_, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200...302).contains(http.statusCode) {
                return url
            }
        }
        throw APIError.noInstances
    }

    private func loadMeta() async {
        async let videoTask    = api.video(id: videoId)
        async let commentsTask = api.comments(videoId: videoId, sortBy: commentSort, source: .youtube)
        async let sponsorTask  = fetchSponsorSegments()
        do {
            let v = try await videoTask
            video = v; videoLoadError = nil; WatchStore.shared.record(video: v.asVideoObject)
            Task { channel = try? await api.channel(id: v.authorId) }
        } catch { videoLoadError = error.localizedDescription }
        if let c = try? await commentsTask { comments = c.comments; continuation = c.continuation }
        sponsorSegments = await sponsorTask
        isLoadingMeta = false
        isLoadingComments = false
    }

    private func wirePositionSaving(player: AVPlayer) {
        let vid = videoId
        positionObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main
        ) { [weak player] _ in
            guard let pos = player?.currentTime().seconds, pos > 5 else { return }
            WatchStore.shared.updateProgress(videoId: vid, seconds: pos)
        }
    }

    private func reloadComments() async {
        isLoadingComments = true
        comments = []; continuation = nil
        defer { isLoadingComments = false }
        if let c = try? await api.comments(videoId: videoId, sortBy: commentSort, source: .youtube) {
            comments = c.comments; continuation = c.continuation
        }
    }

    private func fetchSponsorSegments() async -> [SponsorSegment] {
        let s = AppSettings.shared
        guard s.sponsorBlockEnabled, !s.sponsorBlockCategories.isEmpty else { return [] }
        let cats = s.sponsorBlockCategories.map { "\"\($0)\"" }.joined(separator: ",")
        let catJSON = "[\(cats)]"
        let encoded = catJSON.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? catJSON
        let urlStr = "https://sponsor.ajay.app/api/skipSegments?videoID=\(videoId)&categories=\(encoded)"
        guard let url = URL(string: urlStr) else { return [] }
        guard let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        return (try? JSONDecoder().decode([SponsorSegment].self, from: data)) ?? []
    }

    private func wireSponsorBlock(player: AVPlayer) {
        guard !sponsorSegments.isEmpty, AppSettings.shared.sponsorBlockEnabled else { return }
        let segs = sponsorSegments
        let times = segs.map { NSValue(time: CMTime(seconds: $0.start, preferredTimescale: 600)) }
        var skipping = false
        sponsorObserver = player.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak player] in
            guard let player, !skipping else { return }
            let now = player.currentTime().seconds
            if let seg = segs.first(where: { now >= $0.start && now < $0.end }) {
                skipping = true
                player.seek(to: CMTime(seconds: seg.end, preferredTimescale: 600)) { finished in
                    skipping = false
                    if !finished { player.seek(to: CMTime(seconds: seg.end, preferredTimescale: 600)) }
                }
            }
        }
    }

    private func loadMoreComments(_ cont: String) async {
        isLoadingMoreComments = true
        defer { isLoadingMoreComments = false }
        if let resp = try? await api.moreComments(videoId: videoId, continuation: cont) {
            comments += resp.comments; continuation = resp.continuation
        } else {
            continuation = nil
        }
    }

    private func cleanup() {
        let pos = player?.currentTime().seconds ?? 0
        if let v = video {
            WatchStore.shared.record(video: v.asVideoObject)
            if pos > 5 { WatchStore.shared.updateProgress(videoId: videoId, seconds: pos) }
        }
        controller.player = nil

        if let p = player, p.timeControlStatus != .paused, let v = video {
            var tObs: [Any] = []
            var ncObs: [Any] = []
            if let o = positionObserver { tObs.append(o); positionObserver = nil }
            if let o = sponsorObserver  { tObs.append(o); sponsorObserver = nil }
            if let o = loopObserver     { ncObs.append(o); loopObserver = nil }
            MiniPlayerState.shared.activate(
                player: p, title: v.title, videoId: videoId,
                thumbnailURL: v.bestThumbnailURL, timeObservers: tObs, ncObservers: ncObs
            )
            player = nil
            return
        }

        player?.pause()
        removeObservers()
        player = nil
    }

    private func removeObservers() {
        if let obs = sponsorObserver  { player?.removeTimeObserver(obs); sponsorObserver = nil }
        if let obs = positionObserver { player?.removeTimeObserver(obs); positionObserver = nil }
        if let obs = loopObserver     { NotificationCenter.default.removeObserver(obs); loopObserver = nil }
    }
}

// MARK: - Native video player with PiP + key handling

private struct NativeVideoPlayer: NSViewRepresentable {
    let player: AVPlayer
    let controller: PlayerController

    class Coordinator: NSObject {
        var monitor: Any?
        weak var controller: PlayerController?

        deinit { if let m = monitor { NSEvent.removeMonitor(m) } }

        func start() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                return self?.handle(event) ?? event
            }
        }

        func handle(_ event: NSEvent) -> NSEvent? {
            let r = NSApp.keyWindow?.firstResponder
            guard !(r is NSTextView || r is NSTextField) else { return event }
            guard let c = controller else { return event }

            guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }

            switch event.keyCode {
            case 49: c.togglePlayPause()  // Space
            case 123: c.seek(by: -5)      // ←
            case 124: c.seek(by: 5)       // →
            case 38:  c.seek(by: -10)     // J
            case 40:  c.togglePlayPause() // K
            case 37:  c.seek(by: 10)      // L
            case 46:  c.toggleMute()      // M
            case 3:   c.enterFullScreen() // F
            default: return event
            }
            return nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.allowsPictureInPicturePlayback = true
        let c = context.coordinator
        c.controller = controller
        c.start()
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        context.coordinator.controller = controller
    }
}

// MARK: - Comment row

private func formatCount(_ n: Int) -> String {
    if n < 1_000 { return "\(n)" }
    if n < 1_000_000 { return String(format: "%.1fK", Double(n) / 1_000) }
    return String(format: "%.1fM", Double(n) / 1_000_000)
}

struct CommentRow: View {
    let comment: Comment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: comment.avatarURL) { phase in
                if case .success(let img) = phase {
                    img.resizable().scaledToFill()
                } else {
                    Image(systemName: "person.circle.fill")
                        .font(.title2).foregroundStyle(.quaternary)
                }
            }
            .frame(width: 32, height: 32).clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.author).font(.caption.weight(.semibold))
                    Text(comment.publishedText).font(.caption).foregroundStyle(.tertiary)
                }
                Text(comment.content)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if comment.likeCount > 0 {
                    Label(formatCount(comment.likeCount), systemImage: "hand.thumbsup")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 8)
    }
}
