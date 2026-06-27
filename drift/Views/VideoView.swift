import SwiftUI
import AVKit
import MediaPlayer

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
    @State private var videoGravity: AVLayerVideoGravity = .resizeAspect

    // Quality
    @State private var selectedQuality: String = ""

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
    @State private var showStats = false
    @State private var sleepTimerRemaining: Int?
    @State private var sleepTimerTask: Task<Void, Never>?

    // Chapters
    @State private var chapters: [Chapter] = []
    @State private var currentChapter: Chapter?

    // Captions
    @State private var captionCues: [VTTCue] = []
    @State private var captionTimeObserver: Any?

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
        .navigationTitle(video?.title ?? "")
        .navigationSubtitle(video?.author ?? "")
        .toolbar { toolbarContent }
        .task { await loadAll() }
        .onChange(of: commentSort) { Task { await reloadComments() } }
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
                    VideoChaptersView(
                        chapters: chapters,
                        currentChapter: currentChapter,
                        duration: Double(video?.lengthSeconds ?? 0),
                        onSeek: { time in
                            player?.seek(to: CMTime(seconds: time, preferredTimescale: 600))
                        }
                    )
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

                        // Chapter markers on timeline
                        if chapters.count > 1, let dur = video?.lengthSeconds, dur > 0 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    ForEach(chapters) { ch in
                                        let fraction = ch.startTime / Double(dur)
                                        Rectangle()
                                            .fill(Color.accentColor)
                                            .frame(width: 2)
                                            .offset(x: CGFloat(fraction) * geo.size.width)
                                    }
                                }
                                .frame(height: 44)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                                .allowsHitTesting(false)
                            }
                        }

                        // Caption overlay
                        if !captionCues.isEmpty, let p = player {
                            OverlayRegion(alignment: .bottom) {
                                CaptionOverlayView(
                                    cues: captionCues,
                                    currentTime: p.currentTime().seconds
                                )
                            }
                        }

                        // Stats overlay
                        if showStats, let p = player {
                            OverlayRegion(alignment: .topTrailing) {
                                StatsOverlayView(player: p)
                                    .padding(8)
                            }
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .coordinateSpace(name: PlayerCoordinateSpace.playerFrame.rawValue)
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
                    if let obs = captionTimeObserver { player?.removeTimeObserver(obs); captionTimeObserver = nil }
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
                        let rest = Int(dur - (player?.currentTime().seconds ?? 0))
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
            selectedQuality = AppSettings.shared.preferredQuality
            wireSponsorBlock(player: p)
            applyLoop()
            wirePositionSaving(player: p)
            wireCaptionTracking(player: p)
            setupRemoteCommands()
            updateNowPlaying()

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
        async let chaptersTask = YtDlpBridge.chapters(for: videoId)
        do {
            let v = try await videoTask
            video = v; videoLoadError = nil; WatchStore.shared.record(video: v.asVideoObject)
            Task { channel = try? await api.channel(id: v.authorId) }
        } catch { videoLoadError = error.localizedDescription }
        if let c = try? await commentsTask { comments = c.comments; continuation = c.continuation }
        sponsorSegments = await sponsorTask
        chapters = (try? await chaptersTask) ?? []

        // Captions
        if AppSettings.shared.captionsEnabled, let caps = video?.captions, !caps.isEmpty {
            let preferredLang = AppSettings.shared.captionLanguage
            let target = caps.first(where: { $0.languageCode == preferredLang }) ?? caps.first
            if let t = target {
                if let vtt = try? await api.captionWebVTT(id: videoId, label: t.label) {
                    captionCues = VTTParser.parse(vtt)
                }
            }
        }

        isLoadingMeta = false
        isLoadingComments = false
    }

    private func wirePositionSaving(player: AVPlayer) {
        let vid = videoId
        let chaps = chapters
        positionObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main
        ) { [weak self, weak player] _ in
            guard let self, let p = player else { return }
            let pos = p.currentTime().seconds
            if pos > 5 {
                WatchStore.shared.updateProgress(videoId: vid, seconds: pos)
            }
            if !chaps.isEmpty {
                currentChapter = chaps.last(where: { $0.startTime <= pos && $0.endTime > pos })
            }
            updateNowPlaying()
        }
    }

    private func wireCaptionTracking(player: AVPlayer) {
        guard !captionCues.isEmpty else { return }
        captionTimeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] _ in
            self?.updateNowPlaying()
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
        AppSettings.shared.preferredQuality = selectedQuality
        controller.player = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil

        if let p = player, p.timeControlStatus != .paused, let v = video {
            var tObs: [Any] = []
            var ncObs: [Any] = []
            if let o = positionObserver   { tObs.append(o); positionObserver = nil }
            if let o = sponsorObserver    { tObs.append(o); sponsorObserver = nil }
            if let o = loopObserver       { ncObs.append(o); loopObserver = nil }
            if let o = captionTimeObserver { tObs.append(o); captionTimeObserver = nil }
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
        if let obs = sponsorObserver    { player?.removeTimeObserver(obs); sponsorObserver = nil }
        if let obs = positionObserver   { player?.removeTimeObserver(obs); positionObserver = nil }
        if let obs = loopObserver       { NotificationCenter.default.removeObserver(obs); loopObserver = nil }
        if let obs = captionTimeObserver { player?.removeTimeObserver(obs); captionTimeObserver = nil }
    }

    // MARK: - Quality switching

    private func switchQuality(to qualityId: String) async {
        guard qualityId != selectedQuality, let p = player else { return }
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
            wireCaptionTracking(player: newPlayer)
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
        info[MPMediaItemPropertyMediaType] = MPMediaType.video.rawValue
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

        center.playCommand.addTarget { [weak self] _ in
            self?.player?.play()
            self?.player?.rate = self?.playbackRate ?? 1.0
            self?.updateNowPlaying()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.player?.pause()
            self?.updateNowPlaying()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let p = self?.player else { return .commandFailed }
            if p.timeControlStatus == .paused {
                p.rate = self?.playbackRate ?? 1.0
            } else {
                p.pause()
            }
            self?.updateNowPlaying()
            return .success
        }

        center.skipBackwardCommand.addTarget { [weak self] _ in
            self?.seek(by: -10)
            self?.updateNowPlaying()
            return .success
        }
        center.skipForwardCommand.addTarget { [weak self] _ in
            self?.seek(by: 10)
            self?.updateNowPlaying()
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.preferredIntervals = [10]

        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.player?.seek(to: CMTime(seconds: e.positionTime, preferredTimescale: 600))
            self?.updateNowPlaying()
            return .success
        }

        center.changePlaybackRateCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            self?.player?.rate = e.playbackRate
            self?.playbackRate = e.playbackRate
            self?.updateNowPlaying()
            return .success
        }
    }

    private func seek(by seconds: Double) {
        guard let p = player else { return }
        let t = max(0, p.currentTime().seconds + seconds)
        p.seek(to: CMTime(seconds: t, preferredTimescale: 600))
    }

    // MARK: - Captions

    private func reloadCaptions() async {
        guard let caps = video?.captions, !caps.isEmpty else { return }
        let preferredLang = AppSettings.shared.captionLanguage
        let target = caps.first(where: { $0.languageCode == preferredLang }) ?? caps.first
        guard let t = target else { return }
        if let vtt = try? await api.captionWebVTT(id: videoId, label: t.label) {
            captionCues = VTTParser.parse(vtt)
            if let p = player { wireCaptionTracking(player: p) }
        }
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
