import SwiftUI
import AVKit

struct VideoView: View {
    let videoId: String
    @Environment(SubscriptionStore.self) private var store

    @State private var player: AVPlayer?
    @State private var video: Video?
    @State private var comments: [Comment] = []
    @State private var continuation: String?
    @State private var sponsorSegments: [SponsorSegment] = []
    @State private var sponsorObserver: Any?
    @State private var streamError: String?
    @State private var isLoadingStream = true
    @State private var isLoadingMeta = true
    @State private var isLoadingMoreComments = false
    @State private var descriptionExpanded = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            playerPane
            Divider()
            infoPane
                .frame(width: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(video?.title ?? "")
        .navigationSubtitle(video?.author ?? "")
        .task { await loadAll() }
        .onDisappear { cleanup() }
    }

    // MARK: - Player pane (left)

    private var playerPane: some View {
        ZStack {
            Color.black

            if let player {
                VideoPlayer(player: player)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            } else if isLoadingStream {
                ZStack {
                    // show blurred thumbnail while stream is fetching
                    if let url = video?.bestThumbnailURL {
                        AsyncImage(url: url) { phase in
                            if case .success(let img) = phase {
                                img.resizable().aspectRatio(16/9, contentMode: .fit)
                                    .blur(radius: 16).clipped()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .aspectRatio(16/9, contentMode: .fit)
                    }
                    ProgressView().tint(.white).scaleEffect(1.4)
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16/9, contentMode: .fit)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "play.slash")
                        .font(.system(size: 40))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(streamError ?? "Playback failed")
                        .foregroundStyle(.white.opacity(0.8))
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16/9, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Info pane (right sidebar)

    private var infoPane: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let video {
                    // Title
                    Text(video.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding([.horizontal, .top])

                    // Channel row
                    HStack(spacing: 10) {
                        NavigationLink(value: NavDestination.channel(video.authorId)) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                                Text(video.author)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        if store.isSubscribed(video.authorId) {
                            Button("Subscribed") {
                                withAnimation(.spring(duration: 0.25)) {
                                    store.toggle(id: video.authorId, name: video.author)
                                }
                            }
                            .buttonStyle(.bordered).controlSize(.small)
                        } else {
                            Button("Subscribe") {
                                withAnimation(.spring(duration: 0.25)) {
                                    store.toggle(id: video.authorId, name: video.author)
                                }
                            }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // Stats
                    let meta = [video.formattedViewCount(), video.publishedText,
                                video.likeCount > 0 ? formatCount(video.likeCount) + " likes" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                            .padding(.top, 4)
                    }

                    // Description
                    if !video.description.isEmpty {
                        Divider().padding([.horizontal, .top])
                        DisclosureGroup(isExpanded: $descriptionExpanded) {
                            Text(video.description)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 6)
                        } label: {
                            Text("Description")
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 10)
                    }
                } else if isLoadingMeta {
                    HStack {
                        ProgressView()
                        Text("Loading…").foregroundStyle(.secondary).font(.callout)
                    }
                    .padding()
                }

                // Comments
                Divider().padding(.horizontal)
                commentsSection
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    @ViewBuilder
    private var commentsSection: some View {
        if !comments.isEmpty {
            HStack {
                Text("Comments")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(comments.count)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            ForEach(comments) { comment in
                CommentRow(comment: comment)
                    .padding(.horizontal)
                Divider().padding(.leading, 56)
            }

            // auto-load more on scroll
            if let cont = continuation {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding()
                    .id(cont)
                    .onAppear {
                        guard !isLoadingMoreComments else { return }
                        Task { await loadMoreComments(cont) }
                    }
            }
        } else if isLoadingMeta {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding()
        }
    }

    // MARK: - Data loading

    private func loadAll() async {
        isLoadingStream = true; isLoadingMeta = true
        async let streamTask = YtDlpBridge.streamURL(for: videoId)
        async let videoTask = InvidiousAPI.video(id: videoId)
        async let commentsTask = InvidiousAPI.comments(videoId: videoId)
        async let sponsorTask = fetchSponsorSegments()

        if let v = try? await videoTask { video = v }
        if let c = try? await commentsTask {
            comments = c.comments
            continuation = c.continuation
        }
        sponsorSegments = await sponsorTask
        isLoadingMeta = false

        do {
            let url = try await streamTask
            let p = AVPlayer(url: url)
            player = p
            wireSponsorBlock(player: p)
            p.play()
            streamError = nil
        } catch {
            streamError = error.localizedDescription
        }
        isLoadingStream = false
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
            comments += resp.comments
            continuation = resp.continuation
        } else {
            continuation = nil
        }
    }

    private func cleanup() {
        player?.pause()
        if let obs = sponsorObserver { player?.removeTimeObserver(obs) }
        sponsorObserver = nil
    }
}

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
                        .font(.title2)
                        .foregroundStyle(.quaternary)
                }
            }
            .frame(width: 32, height: 32)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.author)
                        .font(.caption.weight(.semibold))
                    Text(comment.publishedText)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Text(comment.content)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if comment.likeCount > 0 {
                    Label(formatCount(comment.likeCount), systemImage: "hand.thumbsup")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 8)
    }
}
