import AppKit
import AVKit
import MediaPlayer
import OSLog
import SwiftUI

private let log = Logger(subsystem: "com.nandanvarma.drift", category: "VideoView")

// MARK: - Download state

enum DownloadState: Equatable {
    case idle
    case downloading
    case done(URL)
    case failed(String)
}

// MARK: - VideoView

struct VideoView: View {
    let videoId: String
    var preview: VideoPreview?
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
    @State private var videoGravity: AVLayerVideoGravity = .resizeAspect

    // Quality
    @State private var selectedQuality: String = ""

    // Metadata
    @State private var video: VideoDetail?
    @State private var channel: ChannelDetail?
    @State private var isLoadingMeta = true
    @State private var videoLoadError: String?

    // Download
    @State private var downloadState: DownloadState = .idle

    // Comments
    @State private var comments: [Comment] = []
    @State private var continuation: String?
    @State private var commentSort: CommentSort = .top
    @State private var isLoadingComments = false
    @State private var commentsLoaded = false
    @State private var isLoadingMoreComments = false

    // SponsorBlock
    @State private var sponsorSegments: [SponsorSegment] = []

    // UI
    @State private var descriptionExpanded = false
    @State private var resumedFrom: Double?
    @State private var showStats = false
    @State private var sleepTimerRemaining: Int?
    @State private var sleepTimerTask: Task<Void, Never>?

    // Chapters
    @State private var chapters: [Chapter] = []

    // Captions
    @State private var captionCues: [VTTCue] = []

    // Storyboard thumbnail preview
    @State private var hoverTime: Double?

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
        .navigationTitle(video?.title ?? preview?.title ?? "")
        .navigationSubtitle(video?.author ?? preview?.author ?? "")
        .toolbar { toolbarContent }
        .task { await loadAll() }
        .onChange(of: commentSort) {
            guard commentsLoaded else { return }
            Task { await reloadComments() }
        }
        .onChange(of: playbackRate) {
            controller.playbackRate = playbackRate
            guard let p = player, p.timeControlStatus != .paused else { return }
            p.rate = playbackRate
            updateNowPlaying()
        }
        .onDisappear { cleanup() }
        .focusedSceneValue(\.playerController, controller)
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                metaSection
                if !chapters.isEmpty {
                    // AVPlayer.currentTime() isn't @Observable, so currentChapter must be
                    // recomputed on a timer rather than relying on SwiftUI's normal diffing —
                    // see "Reactive AVPlayer Properties" in CLAUDE.md.
                    TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                        VideoChaptersView(
                            chapters: chapters,
                            currentChapter: currentChapter,
                            duration: Double(video?.lengthSeconds ?? 0),
                            onSeek: { time in
                                player?.seek(to: CMTime(seconds: time, preferredTimescale: 600))
                            }
                        )
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                }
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
                NativeVideoPlayer(
                    player: player,
                    controller: controller,
                    videoGravity: videoGravity,
                    overlayContent: PlayerOverlayContainer {
                        // Scrubber thumbnail preview
                        if let t = hoverTime, let sbs = video?.storyboards, !sbs.isEmpty {
                            OverlayRegion(alignment: .bottom) {
                                StoryboardThumbnailView(
                                    storyboards: sbs,
                                    time: t,
                                    videoDuration: Double(video?.lengthSeconds ?? 0)
                                )
                                .padding(.bottom, 44)
                            }
                        }

                        // Hover tracking for scrubber thumbnails
                        if !(video?.storyboards ?? []).isEmpty {
                            GeometryReader { geo in
                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(height: 44)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                                    .onContinuousHover { phase in
                                        switch phase {
                                        case .active(let point):
                                            let fraction = point.x / geo.size.width
                                            let time = fraction * Double(video?.lengthSeconds ?? 0)
                                            hoverTime = time
                                        case .ended:
                                            hoverTime = nil
                                        }
                                    }
                            }
                        }

                        // Caption overlay — TimelineView drives per-frame time reads
                        if !captionCues.isEmpty {
                            OverlayRegion(alignment: .bottom) {
                                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                                    CaptionOverlayView(
                                        cues: captionCues,
                                        currentTime: player.currentTime().seconds
                                    )
                                }
                            }
                        }

                        // Stats overlay
                        if showStats {
                            OverlayRegion(alignment: .topTrailing) {
                                StatsOverlayView(player: player)
                                    .padding(8)
                            }
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .coordinateSpace(name: PlayerCoordinateSpace.playerFrame.rawValue)
            } else if isLoadingStream {
                ZStack {
                    AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")) { phase in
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

    @ViewBuilder
    private var previewHeader: some View {
        if let preview {
            Text(preview.title)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.horizontal).padding(.top, 12).padding(.bottom, 10)

            if preview.authorId.isEmpty {
                Text(preview.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                    .padding(.horizontal).padding(.bottom, 10)
            } else {
                NavigationLink(value: NavDestination.channel(preview.authorId)) {
                    Text(preview.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .buttonStyle(.plain)
                .padding(.horizontal).padding(.bottom, 10)
            }
        }
    }

    private var metaSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isLoadingMeta {
                previewHeader
                HStack {
                    ProgressView()
                    Text(preview == nil ? "Loading…" : "Loading details…").foregroundStyle(.secondary).font(.callout)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal).padding(.bottom, 12)
                .padding(.top, preview == nil ? 12 : 0)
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

                // Actions
                actionsRow.padding(.top, 10)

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
            } else if let preview {
                previewHeader
                VStack(alignment: .leading, spacing: 8) {
                    Label("Could not load full video details", systemImage: "wifi.exclamationmark")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    if let err = videoLoadError {
                        Text(err).foregroundStyle(.tertiary).font(.caption)
                    }
                    Button("Retry") { Task { await loadAll() } }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                }
                .padding(.horizontal).padding(.bottom, 12)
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

    // MARK: - Actions

    private var youtubeURL: URL? { URL(string: "https://youtu.be/\(videoId)") }

    private var downloadsDirectory: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    private var actionsRow: some View {
        HStack(spacing: 10) {
            if let youtubeURL {
                ShareLink(item: youtubeURL) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered).controlSize(.small)
            }

            downloadButton

            if let youtubeURL {
                Button {
                    NSWorkspace.shared.open(youtubeURL)
                } label: {
                    Label("Open in Browser", systemImage: "safari")
                }
                .buttonStyle(.bordered).controlSize(.small)
            }

            Spacer()
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var downloadButton: some View {
        switch downloadState {
        case .idle:
            Button {
                Task { await startDownload() }
            } label: {
                Label("Download", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.bordered).controlSize(.small)
        case .downloading:
            Button {} label: {
                Label("Downloading…", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.bordered).controlSize(.small)
            .disabled(true)
        case .done(let fileURL):
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            } label: {
                Label("Show in Finder", systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(.bordered).controlSize(.small)
            .tint(.green)
        case .failed(let message):
            Button {
                Task { await startDownload() }
            } label: {
                Label("Retry Download", systemImage: "exclamationmark.circle")
            }
            .buttonStyle(.bordered).controlSize(.small)
            .help(message)
        }
    }

    private func startDownload() async {
        downloadState = .downloading
        do {
            let fileURL = try await YtDlpBridge.downloadVideo(
                videoId: videoId,
                formatId: selectedQuality.isEmpty ? "best" : selectedQuality,
                destinationDirectory: downloadsDirectory
            )
            downloadState = .done(fileURL)
        } catch {
            downloadState = .failed(error.localizedDescription)
        }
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

            Divider().frame(height: 14).padding(.horizontal, 8)

            Picker("Quality", selection: $selectedQuality) {
                ForEach(YtDlpBridge.qualityFormats, id: \.id) { q in
                    Text(q.label).tag(q.id)
                }
            }
            .pickerStyle(.menu).labelsHidden().frame(width: 100)
            .disabled(player == nil)
            .onChange(of: selectedQuality) { newQuality in
                guard !newQuality.isEmpty else { return }
                Task { await switchQuality(to: newQuality) }
            }

            Divider().frame(height: 14).padding(.horizontal, 8)

            Button {
                videoGravity = videoGravity == .resizeAspect ? .resizeAspectFill : .resizeAspect
            } label: {
                Label("Fill", systemImage: videoGravity == .resizeAspect ? "rectangle.arrowtriangle.2.outward" : "rectangle.arrowtriangle.2.inward")
                    .font(.caption)
                    .foregroundStyle(videoGravity == .resizeAspect ? .secondary : Color.accentColor)
            }
            .buttonStyle(.plain)
            .help(videoGravity == .resizeAspect ? "Fill screen" : "Fit to screen")

            Divider().frame(height: 14).padding(.horizontal, 8)

            Button {
                AppSettings.shared.captionsEnabled.toggle()
                if AppSettings.shared.captionsEnabled {
                    Task { await reloadCaptions() }
                } else {
                    captionCues = []
                }
            } label: {
                Label("Captions", systemImage: AppSettings.shared.captionsEnabled ? "captions.bubble.fill" : "captions.bubble")
                    .font(.caption)
                    .foregroundStyle(AppSettings.shared.captionsEnabled ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(AppSettings.shared.captionsEnabled ? "Captions: on" : "Captions: off")

            Divider().frame(height: 14).padding(.horizontal, 8)

            Button {
                showStats.toggle()
            } label: {
                Label("Stats", systemImage: "chart.bar")
                    .font(.caption)
                    .foregroundStyle(showStats ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help("Show playback stats")

            Divider().frame(height: 14).padding(.horizontal, 8)

            Menu {
                Button("Off") { cancelSleepTimer() }
                Button("15 minutes") { startSleepTimer(after: 15 * 60) }
                Button("30 minutes") { startSleepTimer(after: 30 * 60) }
                Button("60 minutes") { startSleepTimer(after: 60 * 60) }
                if let dur = video?.lengthSeconds {
                    Button("End of video") {
                        let rest = Int(Double(dur) - (player?.currentTime().seconds ?? 0))
                        if rest > 0 { startSleepTimer(after: rest) }
                    }
                }
            } label: {
                Label(
                    sleepTimerRemaining.map { "Sleep \(formatDuration($0))" } ?? "Sleep",
                    systemImage: "timer"
                )
                .font(.caption)
                .foregroundStyle(sleepTimerRemaining != nil ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)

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
                NavigationLink(value: NavDestination.video(
                    id: v.videoId,
                    preview: VideoPreview(title: v.title, author: v.author, authorId: v.authorId)
                )) {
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
                if commentsLoaded {
                    Picker("Sort", selection: $commentSort) {
                        ForEach(CommentSort.allCases, id: \.self) { s in Text(s.label).tag(s) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    .frame(width: 130)
                    .disabled(isLoadingComments)
                    .opacity(comments.isEmpty && !isLoadingComments ? 0 : 1)
                }
            }
            .padding(.horizontal).padding(.vertical, 10)

            if isLoadingComments {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if !commentsLoaded {
                Button {
                    Task { await reloadComments() }
                } label: {
                    Label("Show Comments", systemImage: "bubble.left.and.bubble.right")
                }
                .buttonStyle(.bordered).controlSize(.small)
                .padding(.horizontal).padding(.bottom, 12)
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
        log.debug("loadAll videoId=\(videoId)")
        isLoadingMeta = true
        watchStore.trackIfNeeded(videoId: videoId)

        if MiniPlayerState.shared.videoId == videoId, let p = MiniPlayerState.shared.reclaim() {
            log.debug("reclaimed mini-player player")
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

        // Run metadata loading and stream loading concurrently
        async let meta: () = loadMeta()

        do {
            let start = Date()
            let url = try await streamURL()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            log.debug("streamURL resolved in \(ms)ms url=\(url.absoluteString.prefix(80))")
            let p = makePlayer(url: url)
            player = p
            playbackRate = AppSettings.shared.defaultPlaybackSpeed
            isLooping = AppSettings.shared.loopVideos
            selectedQuality = AppSettings.shared.preferredQuality
            wireSponsorBlock(player: p)
            applyLoop()
            wirePositionSaving(player: p)
            setupRemoteCommands()
            updateNowPlaying()

            controller.player = p
            controller.videoId = videoId
            controller.playbackRate = playbackRate

            let saved = AppSettings.shared.resumePlayback ? (watchStore.progress(for: videoId) ?? 0) : 0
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

        await meta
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
        log.debug("loadMeta start videoId=\(videoId)")
        async let videoTask    = api.video(id: videoId)
        async let sponsorTask  = fetchSponsorSegments()
        async let chaptersTask = YtDlpBridge.chapters(for: videoId)
        do {
            let v = try await videoTask
            log.debug("video loaded title=\"\(v.title)\" descLen=\(v.description.count)")
            video = v; videoLoadError = nil
            watchStore.record(video: v.asVideoObject)
            Task { channel = try? await api.channel(id: v.authorId) }
            if AppSettings.shared.captionsEnabled, !v.captions.isEmpty {
                let preferredLang = AppSettings.shared.captionLanguage
                let target = v.captions.first(where: { $0.languageCode == preferredLang }) ?? v.captions.first
                if let t = target, let vtt = await fetchCaptionVTT(caption: t) {
                    captionCues = VTTParser.parse(vtt)
                    log.debug("captions loaded count=\(captionCues.count)")
                }
            }
        } catch {
            log.error("video API failed: \(error.localizedDescription)")
            videoLoadError = error.localizedDescription
        }
        sponsorSegments = await sponsorTask
        chapters = (try? await chaptersTask) ?? []
        log.debug("chapters=\(chapters.count) sponsor=\(sponsorSegments.count)")
        isLoadingMeta = false
        log.debug("loadMeta done")
    }

    private var currentChapter: Chapter? {
        guard let pos = player?.currentTime().seconds else { return nil }
        return chapters.last(where: { $0.startTime <= pos && $0.endTime > pos })
    }

    private func wirePositionSaving(player: AVPlayer) {
        let vid = videoId
        positionObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main
        ) { [weak player] _ in
            guard let p = player else { return }
            let pos = p.currentTime().seconds
            if pos > 5 {
                WatchStore.shared.updateProgress(videoId: vid, seconds: pos)
            }
        }
    }

    private func reloadComments() async {
        isLoadingComments = true
        comments = []; continuation = nil
        defer { isLoadingComments = false; commentsLoaded = true }
        if let c = try? await api.comments(videoId: videoId, sortBy: commentSort, source: .youtube) {
            comments = c.comments; continuation = c.continuation
        }
    }

    private func fetchSponsorSegments() async -> [SponsorSegment] {
        let s = AppSettings.shared
        guard s.sponsorBlockEnabled, !s.sponsorBlockCategories.isEmpty else { return [] }
        let catJSON = "[\(s.sponsorBlockCategories.map { "\"\($0)\"" }.joined(separator: ","))]"
        var comps = URLComponents(string: "https://sponsor.ajay.app/api/skipSegments")!
        comps.queryItems = [URLQueryItem(name: "videoID", value: videoId),
                            URLQueryItem(name: "categories", value: catJSON)]
        guard let url = comps.url else { return [] }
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
            watchStore.record(video: v.asVideoObject)
            if pos > 5 { watchStore.updateProgress(videoId: videoId, seconds: pos) }
        }
        AppSettings.shared.preferredQuality = selectedQuality
        controller.player = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.removeTarget(nil)
        center.pauseCommand.removeTarget(nil)
        center.togglePlayPauseCommand.removeTarget(nil)
        center.skipBackwardCommand.removeTarget(nil)
        center.skipForwardCommand.removeTarget(nil)
        center.changePlaybackPositionCommand.removeTarget(nil)
        center.changePlaybackRateCommand.removeTarget(nil)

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

    // MARK: - Quality switching

    private func switchQuality(to qualityId: String) async {
        guard let p = player else { return }
        let savedTime = p.currentTime().seconds
        let wasPlaying = p.timeControlStatus != .paused
        selectedQuality = qualityId
        AppSettings.shared.preferredQuality = qualityId

        isLoadingStream = true
        do {
            let url = try await streamURL()
            let newPlayer = makePlayer(url: url)
            let rate = playbackRate
            await newPlayer.seek(to: CMTime(seconds: savedTime, preferredTimescale: 600))
            newPlayer.rate = wasPlaying ? rate : 0

            removeObservers()

            player = newPlayer
            controller.player = newPlayer
            controller.videoId = videoId

            wireSponsorBlock(player: newPlayer)
            applyLoop()
            wirePositionSaving(player: newPlayer)
            updateNowPlaying()

            streamError = nil
        } catch {
            streamError = error.localizedDescription
        }
        isLoadingStream = false
    }

    // MARK: - Now Playing / Media Center

    private func updateNowPlaying() {
        guard let v = video, let p = player else { return }
        var info = [String: Any]()

        info[MPMediaItemPropertyTitle] = v.title
        info[MPMediaItemPropertyArtist] = v.author
        info[MPMediaItemPropertyAlbumTitle] = "YouTube"
        info[MPMediaItemPropertyMediaType] = MPMediaType.anyVideo.rawValue
        info[MPNowPlayingInfoPropertyIsLiveStream] = v.liveNow
        info[MPMediaItemPropertyPlaybackDuration] = v.lengthSeconds
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = p.currentTime().seconds
        info[MPNowPlayingInfoPropertyPlaybackRate] = p.rate

        if let url = v.bestThumbnailURL {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: url),
                   let image = NSImage(data: data) {
                    info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(
                        boundsSize: image.size
                    ) { _ in image }
                    await MainActor.run {
                        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
                    }
                }
            }
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak controller] _ in
            guard let ctrl = controller else { return .commandFailed }
            ctrl.player?.play()
            ctrl.player?.rate = ctrl.playbackRate
            return .success
        }
        center.pauseCommand.addTarget { [weak controller] _ in
            controller?.player?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak controller] _ in
            guard let ctrl = controller else { return .commandFailed }
            if ctrl.player?.timeControlStatus == .paused {
                ctrl.player?.rate = ctrl.playbackRate
            } else {
                ctrl.player?.pause()
            }
            return .success
        }

        center.skipBackwardCommand.addTarget { [weak controller] _ in
            controller?.seek(by: -10)
            return .success
        }
        center.skipForwardCommand.addTarget { [weak controller] _ in
            controller?.seek(by: 10)
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.preferredIntervals = [10]

        center.changePlaybackPositionCommand.addTarget { [weak controller] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            controller?.player?.seek(to: CMTime(seconds: e.positionTime, preferredTimescale: 600))
            return .success
        }

        center.changePlaybackRateCommand.addTarget { [weak controller] event in
            guard let e = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            controller?.player?.rate = e.playbackRate
            controller?.playbackRate = e.playbackRate
            return .success
        }
    }

    // MARK: - Captions

    private func reloadCaptions() async {
        guard let caps = video?.captions, !caps.isEmpty else { return }
        let preferredLang = AppSettings.shared.captionLanguage
        let target = caps.first(where: { $0.languageCode == preferredLang }) ?? caps.first
        guard let t = target else { return }
        if let vtt = await fetchCaptionVTT(caption: t) {
            captionCues = VTTParser.parse(vtt)
        }
    }

    private func fetchCaptionVTT(caption: Caption) async -> String? {
        if !caption.url.isEmpty, let url = URL(string: caption.url) {
            if let (data, _) = try? await URLSession.shared.data(from: url) {
                return String(data: data, encoding: .utf8)
            }
        }
        return try? await api.captionWebVTT(id: videoId, label: caption.label)
    }

    // MARK: - Sleep timer

    private func startSleepTimer(after seconds: Int) {
        sleepTimerTask?.cancel()
        sleepTimerRemaining = seconds
        sleepTimerTask = Task {
            for remaining in stride(from: seconds, through: 0, by: -1) {
                if Task.isCancelled { return }
                await MainActor.run { sleepTimerRemaining = remaining }
                try? await Task.sleep(for: .seconds(1))
            }
            await MainActor.run {
                player?.pause()
                sleepTimerRemaining = nil
            }
        }
    }

    private func cancelSleepTimer() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerRemaining = nil
    }

    // MARK: - Helpers

    private func formatDuration(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return s > 0 ? "\(m)m \(s)s" : "\(m)m"
    }
}
