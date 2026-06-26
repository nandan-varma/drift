import SwiftUI
import AVKit

struct VideoView: View {
    let videoId: String
    @Environment(SubscriptionStore.self) private var store
    @Environment(WatchStore.self) private var watchStore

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
    @State private var video: Video?
    @State private var isLoadingMeta = true

    // Comments
    @State private var comments: [Comment] = []
    @State private var continuation: String?
    @State private var commentSort: CommentSort = .top
    @State private var isLoadingComments = false
    @State private var isLoadingMoreComments = false

    // SponsorBlock
    @State private var sponsorSegments: [SponsorSegment] = []

    // UI
    @State private var descriptionExpanded = false
    @State private var resumedFrom: Double?

    enum CommentSort: String, CaseIterable {
        case top, new
        var label: String { self == .top ? "Top" : "Newest" }
    }

    private let speeds: [Float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            playerPane
            Divider()
            infoPane.frame(width: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(video?.title ?? "")
        .navigationSubtitle(video?.author ?? "")
        .toolbar { toolbarContent }
        .task { await loadAll() }
        .onChange(of: commentSort) { Task { await reloadComments() } }
        .onChange(of: playbackRate) {
            guard let p = player, p.timeControlStatus != .paused else { return }
            p.rate = playbackRate
        }
        .onDisappear { cleanup() }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            Button {
                if watchStore.isInWatchLater(videoId) {
                    watchStore.removeFromWatchLater(videoId)
                } else if let v = video {
                    watchStore.addToWatchLater(v)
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
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("https://youtu.be/\(videoId)", forType: .string)
            } label: {
                Label("Copy Link", systemImage: "link")
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .help("Copy YouTube link  ⌘⇧L")
        }
    }

    // MARK: - Player pane

    private var playerPane: some View {
        ZStack {
            Color.black
            if let player {
                NativeVideoPlayer(player: player)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            } else if isLoadingStream {
                ZStack {
                    if let url = video?.bestThumbnailURL {
                        AsyncImage(url: url) { phase in
                            if case .success(let img) = phase {
                                img.resizable().aspectRatio(16/9, contentMode: .fit)
                                    .blur(radius: 16).clipped()
                            }
                        }
                        .frame(maxWidth: .infinity).aspectRatio(16/9, contentMode: .fit)
                    }
                    VStack(spacing: 10) {
                        ProgressView().tint(.white).scaleEffect(1.4)
                        if let v = video {
                            Text(v.title)
                                .font(.caption).foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1).frame(maxWidth: 280)
                        }
                    }
                }
                .frame(maxWidth: .infinity).aspectRatio(16/9, contentMode: .fit)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "play.slash").font(.system(size: 40))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(streamError ?? "Playback failed")
                        .foregroundStyle(.white.opacity(0.8)).font(.callout)
                        .multilineTextAlignment(.center).frame(maxWidth: 300)
                    Link("Open on YouTube",
                         destination: URL(string: "https://youtu.be/\(videoId)")!)
                        .font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity).aspectRatio(16/9, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    // MARK: - Info pane

    private var infoPane: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let video {
                    Text(video.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding([.horizontal, .top])

                    HStack(spacing: 10) {
                        NavigationLink(value: NavDestination.channel(video.authorId)) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.circle.fill")
                                    .font(.title3).foregroundStyle(.secondary)
                                Text(video.author)
                                    .font(.subheadline.weight(.medium)).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        if store.isSubscribed(video.authorId) {
                            Button("Subscribed") {
                                withAnimation { store.toggle(id: video.authorId, name: video.author) }
                            }
                            .buttonStyle(.bordered).controlSize(.small)
                        } else {
                            Button("Subscribe") {
                                withAnimation { store.toggle(id: video.authorId, name: video.author) }
                            }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                        }
                    }
                    .padding(.horizontal).padding(.top, 8)

                    let meta = [video.formattedViewCount(), video.publishedText,
                                video.likeCount > 0 ? formatCount(video.likeCount) + " likes" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta).font(.caption).foregroundStyle(.secondary)
                            .padding(.horizontal).padding(.top, 4)
                    }

                    playbackControlsRow.padding(.top, 6)

                    if !video.description.isEmpty {
                        Divider().padding(.horizontal)
                        DisclosureGroup(isExpanded: $descriptionExpanded) {
                            Text(video.description)
                                .font(.callout).foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 6)
                        } label: {
                            Text("Description").font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal).padding(.vertical, 10)
                    }
                } else if isLoadingMeta {
                    HStack {
                        ProgressView()
                        Text("Loading…").foregroundStyle(.secondary).font(.callout)
                    }
                    .padding()
                }

                Divider().padding(.horizontal)
                commentsSection
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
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

    // MARK: - Comments

    @ViewBuilder
    private var commentsSection: some View {
        HStack {
            Text("Comments").font(.subheadline.weight(.semibold))
            Spacer()
            Picker("Sort", selection: $commentSort) {
                ForEach(CommentSort.allCases, id: \.self) { s in
                    Text(s.label).tag(s)
                }
            }
            .pickerStyle(.segmented).labelsHidden()
            .frame(width: 130)
            .disabled(isLoadingComments)
            .opacity(comments.isEmpty && !isLoadingComments ? 0 : 1)
        }
        .padding(.horizontal).padding(.vertical, 10)

        if isLoadingComments {
            ProgressView().frame(maxWidth: .infinity).padding()
        } else if comments.isEmpty && !isLoadingMeta {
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
        isLoadingStream = true; isLoadingMeta = true
        async let streamTask   = YtDlpBridge.streamURL(for: videoId)
        async let videoTask    = InvidiousAPI.video(id: videoId)
        async let commentsTask = InvidiousAPI.comments(videoId: videoId, sortBy: commentSort.rawValue)
        async let sponsorTask  = fetchSponsorSegments()

        if let v = try? await videoTask {
            video = v
            WatchStore.shared.record(video: v)  // record immediately so history is always up to date
        }
        if let c = try? await commentsTask { comments = c.comments; continuation = c.continuation }
        sponsorSegments = await sponsorTask
        isLoadingMeta = false

        do {
            let url = try await streamTask
            let p = AVPlayer(url: url)
            player = p
            playbackRate = AppSettings.shared.defaultPlaybackSpeed
            isLooping = AppSettings.shared.loopVideos
            wireSponsorBlock(player: p)
            applyLoop()
            wirePositionSaving(player: p)

            // Resume from saved position if meaningful
            let saved = WatchStore.shared.progress(for: videoId) ?? 0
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

    private func wirePositionSaving(player: AVPlayer) {
        let vid = videoId
        positionObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 10, preferredTimescale: 1), queue: .main
        ) { [weak player] _ in
            guard let pos = player?.currentTime().seconds, pos > 5 else { return }
            WatchStore.shared.updateProgress(videoId: vid, seconds: pos)
        }
    }

    private func reloadComments() async {
        isLoadingComments = true
        comments = []; continuation = nil
        defer { isLoadingComments = false }
        if let c = try? await InvidiousAPI.comments(videoId: videoId, sortBy: commentSort.rawValue) {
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
                player.seek(to: CMTime(seconds: seg.end, preferredTimescale: 600)) { _ in skipping = false }
            }
        }
    }

    private func loadMoreComments(_ cont: String) async {
        isLoadingMoreComments = true
        defer { isLoadingMoreComments = false }
        if let resp = try? await InvidiousAPI.moreComments(videoId: videoId, continuation: cont) {
            comments += resp.comments; continuation = resp.continuation
        } else {
            continuation = nil
        }
    }

    private func cleanup() {
        // Save final position
        if let p = player {
            let pos = p.currentTime().seconds
            if pos > 5 { WatchStore.shared.updateProgress(videoId: videoId, seconds: pos) }
        }
        player?.pause()
        if let obs = sponsorObserver  { player?.removeTimeObserver(obs); sponsorObserver = nil }
        if let obs = positionObserver { player?.removeTimeObserver(obs); positionObserver = nil }
        if let obs = loopObserver     { NotificationCenter.default.removeObserver(obs); loopObserver = nil }
    }
}

// MARK: - Native video player with PiP

private struct NativeVideoPlayer: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.allowsPictureInPicturePlayback = true
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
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
