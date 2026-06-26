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
    @State private var descriptionExpanded = false
    @State private var isLoadingMoreComments = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Player
                Group {
                    if let player {
                        VideoPlayer(player: player)
                            .aspectRatio(16/9, contentMode: .fit)
                    } else if isLoadingStream {
                        Rectangle()
                            .fill(.black)
                            .aspectRatio(16/9, contentMode: .fit)
                            .overlay { ProgressView().tint(.white) }
                    } else {
                        Rectangle()
                            .fill(.black)
                            .aspectRatio(16/9, contentMode: .fit)
                            .overlay {
                                VStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.white)
                                    Text(streamError ?? "Playback failed").foregroundStyle(.white).font(.caption)
                                }
                                .padding()
                            }
                    }
                }

                if let video {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(video.title).font(.title3.bold())

                        HStack(alignment: .center) {
                            NavigationLink(value: NavDestination.channel(video.authorId)) {
                                HStack(spacing: 8) {
                                    Image(systemName: "person.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(video.author).font(.subheadline.weight(.medium))
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if store.isSubscribed(video.authorId) {
                                Button("Subscribed") { store.toggle(id: video.authorId, name: video.author) }
                                    .buttonStyle(.bordered)
                            } else {
                                Button("Subscribe") { store.toggle(id: video.authorId, name: video.author) }
                                    .buttonStyle(.borderedProminent)
                            }
                        }

                        let meta = [video.formattedViewCount(), video.publishedText,
                                    video.likeCount > 0 ? formatCount(video.likeCount) + " likes" : ""]
                            .filter { !$0.isEmpty }.joined(separator: " · ")
                        if !meta.isEmpty {
                            Text(meta).font(.caption).foregroundStyle(.secondary)
                        }

                        if !video.description.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(video.description)
                                    .font(.callout)
                                    .lineLimit(descriptionExpanded ? nil : 3)
                                Button(descriptionExpanded ? "Show less" : "Show more") {
                                    withAnimation { descriptionExpanded.toggle() }
                                }
                                .font(.caption.weight(.medium))
                            }
                            .padding(12)
                            .background(.secondary.opacity(0.08))
                            .cornerRadius(8)
                        }

                        Divider()

                        if !comments.isEmpty {
                            Text("Comments").font(.headline)
                            ForEach(comments) { comment in
                                CommentRow(comment: comment)
                                Divider()
                            }
                            if let cont = continuation {
                                Button(isLoadingMoreComments ? "Loading…" : "Load more comments") {
                                    guard !isLoadingMoreComments else { return }
                                    Task { await loadMoreComments(cont) }
                                }
                                .disabled(isLoadingMoreComments)
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding()
                } else if isLoadingStream {
                    ProgressView().frame(maxWidth: .infinity).padding()
                }
            }
        }
        .navigationTitle(video?.title ?? "")
        .task { await loadAll() }
        .onDisappear {
            player?.pause()
            if let obs = sponsorObserver { player?.removeTimeObserver(obs) }
            sponsorObserver = nil
        }
    }

    private func loadAll() async {
        isLoadingStream = true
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
                    Image(systemName: "person.circle.fill").foregroundStyle(.secondary)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(comment.author).font(.caption.weight(.semibold))
                    Text("·").foregroundStyle(.secondary)
                    Text(comment.publishedText).font(.caption).foregroundStyle(.secondary)
                }
                Text(comment.content).font(.callout)
                if comment.likeCount > 0 {
                    Label(formatCount(comment.likeCount), systemImage: "hand.thumbsup")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
