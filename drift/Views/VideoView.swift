import AppKit
import AVKit
import OSLog
import SwiftUI

private let log = Logger(subsystem: "com.nandanvarma.drift", category: "VideoView")

struct VideoView: View {
    let videoId: String
    var preview: VideoPreview?
    @Environment(WatchStore.self) private var watchStore
    @Environment(\.apiClient) private var api
    // MARK: - Player
    @State private var player: AVPlayer?
    @State private var streamError: String?
    @State private var isLoadingStream = true
    @State private var playbackRate: Float = 1.0
    @State private var isLooping = false
    @State private var sponsorObserver: Any?
    @State private var loopObserver: Any?
    @State private var positionObserver: Any?
    @State private var videoGravity: AVLayerVideoGravity = .resizeAspect
    // MARK: - Quality
    @State private var selectedQuality: String = ""
    // MARK: - Metadata
    @State private var video: VideoDetail?
    @State private var channel: ChannelDetail?
    @State private var isLoadingMeta = true
    @State private var videoLoadError: String?
    // MARK: - Download
    @State private var downloadState: DownloadState = .idle
    // MARK: - Comments
    @State private var comments: [Comment] = []
    @State private var continuation: String?
    @State private var commentSort: CommentSort = .top
    @State private var isLoadingComments = false
    @State private var commentsLoaded = false
    @State private var isLoadingMoreComments = false
    // MARK: - SponsorBlock
    @State private var sponsorSegments: [SponsorSegment] = []
    // MARK: - UI
    @State private var descriptionExpanded = false
    @State private var resumedFrom: Double?
    @State private var showStats = false
    @State private var sleepTimerRemaining: Int?
    @State private var sleepTimerTask: Task<Void, Never>?
    // MARK: - Chapters
    @State private var chapters: [Chapter] = []
    // MARK: - Captions
    @State private var captionCues: [VTTCue] = []
    // MARK: - Storyboard thumbnail preview
    @State private var hoverTime: Double?
    // MARK: - Commands bridge
    @State private var controller = PlayerController()

    private static let wideLayoutThreshold: CGFloat = 900

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width >= Self.wideLayoutThreshold {
                wideLayout
            } else {
                narrowLayout
            }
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
            if let v = video { MediaCenter.updateNowPlaying(video: v, player: p) }
        }
        .onDisappear { cleanup() }
        .focusedSceneValue(\.playerController, controller)
    }

    private var narrowLayout: some View {
        VStack(spacing: 0) {
            playerPane
            Divider()
            narrowScrollColumn
        }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                playerPane
                Divider()
                mainScrollColumn
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            sidebarRail
                .frame(width: 340)
                .frame(maxHeight: .infinity)
        }
    }

    private var mainScrollColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                metaSection
                Divider().padding(.vertical, 8)
                commentsSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var narrowScrollColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                metaSection
                if !chapters.isEmpty {
                    chaptersTimeline(axis: .horizontal)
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

    private var sidebarRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !chapters.isEmpty {
                    Text("Chapters").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
                    chaptersTimeline(axis: .vertical)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44, maxHeight: 260)
                }
                if let rec = video?.recommendedVideos, !rec.isEmpty {
                    if !chapters.isEmpty { Divider().padding(.vertical, 12).padding(.horizontal, 14) }
                    relatedSection(rec)
                }
            }
        }
    }

    private func chaptersTimeline(axis: Axis) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            VideoChaptersView(
                chapters: chapters,
                currentChapter: currentChapter,
                onSeek: { time in
                    player?.seek(to: CMTime(seconds: time, preferredTimescale: 600))
                },
                axis: axis
            )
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
        VideoPlayerPane(
            videoId: videoId,
            player: player,
            isLoadingStream: isLoadingStream,
            streamError: streamError,
            video: video,
            controller: controller,
            videoGravity: videoGravity,
            captionCues: captionCues,
            hoverTime: $hoverTime,
            resumedFrom: $resumedFrom,
            showStats: $showStats
        )
    }

    // MARK: - Meta

    private var metaSection: some View {
        MetaSectionView(
            preview: preview,
            video: video,
            channel: channel,
            isLoadingMeta: isLoadingMeta,
            videoLoadError: videoLoadError,
            youtubeURL: youtubeURL,
            descriptionExpanded: $descriptionExpanded,
            playbackRate: $playbackRate,
            selectedQuality: $selectedQuality,
            isLooping: Binding(get: { isLooping }, set: { isLooping = $0; applyLoop() }),
            videoGravity: $videoGravity,
            showStats: $showStats,
            sleepTimerRemaining: $sleepTimerRemaining,
            downloadState: $downloadState,
            playerAvailable: player != nil,
            onRetry: { Task { await loadAll() } },
            onToggleCaptions: {
                AppSettings.shared.captionsEnabled.toggle()
                if AppSettings.shared.captionsEnabled {
                    Task { await reloadCaptions() }
                } else {
                    captionCues = []
                }
            },
            onSwitchQuality: { qualityId in Task { await switchQuality(to: qualityId) } },
            onStartSleepTimer: { seconds in startSleepTimer(after: seconds) },
            onCancelSleepTimer: { cancelSleepTimer() },
            onSleepUntilEnd: {
                if let dur = video?.lengthSeconds {
                    let rest = Int(Double(dur) - (player?.currentTime().seconds ?? 0))
                    if rest > 0 { startSleepTimer(after: rest) }
                }
            },
            onStartDownload: { Task { await startDownload() } },
            onRetryDownload: { Task { await startDownload() } }
        )
    }

    // MARK: - Actions

    private var youtubeURL: URL? { URL(string: "https://youtu.be/\(videoId)") }

    private func startDownload() async {
        downloadState = .downloading
        do {
            let fileURL = try await DownloadEngine.start(
                videoId: videoId,
                formatId: selectedQuality.isEmpty ? "best" : selectedQuality
            )
            downloadState = .done(fileURL)
        } catch {
            downloadState = .failed(error.localizedDescription)
        }
    }

    // MARK: - Related

    private func relatedSection(_ videos: [VideoObject]) -> some View {
        RelatedVideosSection(videos: videos)
    }

    // MARK: - Comments

    private var commentsSection: some View {
        CommentsSectionView(
            comments: comments,
            continuation: continuation,
            isLoadingComments: isLoadingComments,
            commentsLoaded: commentsLoaded,
            isLoadingMoreComments: isLoadingMoreComments,
            commentSort: $commentSort,
            onReload: { Task { await reloadComments() } },
            onLoadMore: { cont in Task { await loadMoreComments(cont) } }
        )
    }

}

private extension VideoView {
    // MARK: - Helpers

    func applyLoop() {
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
            isLooping = AppSettings.shared.loopVideos
            selectedQuality = AppSettings.shared.preferredQuality
            controller.player = p
            controller.videoId = videoId
            controller.playbackRate = playbackRate
            isLoadingStream = false
            await loadMeta()
            MediaCenter.setupRemoteCommands(controller: controller)
            if let v = video { MediaCenter.updateNowPlaying(video: v, player: p) }
            wireSponsorBlock(player: p)
            wirePositionSaving(player: p)
            applyLoop()
            return
        } else if MiniPlayerState.shared.player != nil {
            MiniPlayerState.shared.deactivate()
        }
        isLoadingStream = true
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
            applyLoop()
            wirePositionSaving(player: p)
            MediaCenter.setupRemoteCommands(controller: controller)
            if let v = video { MediaCenter.updateNowPlaying(video: v, player: p) }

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
        if let p = player { wireSponsorBlock(player: p) }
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
        async let sponsorTask  = SponsorBlock.fetch(videoId: videoId)
        async let chaptersTask = YtDlpBridge.chapters(for: videoId)
        do {
            let v = try await videoTask
            log.debug("video loaded title=\"\(v.title)\" descLen=\(v.description.count)")
            video = v; videoLoadError = nil
            watchStore.record(video: v.asVideoObject)
            Task { channel = try? await api.channel(id: v.authorId) }
            if AppSettings.shared.captionsEnabled {
                captionCues = await CaptionLoader.load(videoId: videoId, api: api, captions: v.captions)
                log.debug("captions loaded count=\(captionCues.count)")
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

    private func wireSponsorBlock(player: AVPlayer) {
        if let obs = sponsorObserver {
            player.removeTimeObserver(obs)
            sponsorObserver = nil
        }
        guard !sponsorSegments.isEmpty, AppSettings.shared.sponsorBlockEnabled else { return }
        sponsorObserver = SponsorBlock.wire(on: player, segments: sponsorSegments)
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
        MediaCenter.clearRemoteCommands()

        if let p = player, p.timeControlStatus != .paused, let v = video {
            var tObs: [Any] = []
            var ncObs: [Any] = []
            if let o = positionObserver { tObs.append(o); positionObserver = nil }
            if let o = sponsorObserver { tObs.append(o); sponsorObserver = nil }
            if let o = loopObserver { ncObs.append(o); loopObserver = nil }
            MiniPlayerState.shared.activate(
                player: p, title: v.title, videoId: videoId,
                thumbnailURL: v.bestThumbnailURL, timeObservers: tObs, ncObservers: ncObs
            )
            player = nil
            return
        }

        player?.pause(); removeObservers()
        player = nil
    }

    private func removeObservers() {
        if let obs = sponsorObserver { player?.removeTimeObserver(obs); sponsorObserver = nil }
        if let obs = positionObserver { player?.removeTimeObserver(obs); positionObserver = nil }
        if let obs = loopObserver { NotificationCenter.default.removeObserver(obs); loopObserver = nil }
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
            if let v = video { MediaCenter.updateNowPlaying(video: v, player: newPlayer) }

            streamError = nil
        } catch {
            streamError = error.localizedDescription
        }
        isLoadingStream = false
    }

    // MARK: - Captions

    private func reloadCaptions() async {
        captionCues = await CaptionLoader.load(videoId: videoId, api: api, captions: video?.captions ?? [])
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
        sleepTimerTask = nil; sleepTimerRemaining = nil
    }
}
