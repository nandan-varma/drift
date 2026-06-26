import SwiftUI

struct FeedView: View {
    let mode: FeedMode
    @Environment(SubscriptionStore.self) private var store

    @State private var videos: [Video] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 320))]

    private var navTitle: String {
        switch mode {
        case .trending: "Home"
        case .search(let q): "Results for \"\(q)\""
        case .subscriptions(_): "Subscriptions"
        }
    }

    var body: some View {
        Group {
            if isLoading && videos.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let e = error, videos.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                    Text(e).multilineTextAlignment(.center)
                    Button("Retry") { Task { await loadInitial() } }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if videos.isEmpty && !isLoading {
                VStack(spacing: 8) {
                    Image(systemName: mode == .trending ? "house" : "rectangle.stack").font(.largeTitle)
                    Text(mode == .subscriptions([]) ? "Subscribe to channels to see their videos here." : "No results.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(videos) { video in
                            NavigationLink(value: NavDestination.video(video.videoId)) {
                                VideoCard(video: video)
                            }
                            .buttonStyle(.plain)
                        }
                        if hasMore {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .onAppear { Task { await loadMore() } }
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle(navTitle)
        .task(id: mode) { await loadInitial() }
    }

    private func loadInitial() async {
        videos = []; page = 1; hasMore = true; error = nil
        isLoading = true; defer { isLoading = false }
        do {
            let result = try await fetchPage(1)
            videos = result
            // trending has no pagination
            if case .trending = mode { hasMore = false }
            else { hasMore = !result.isEmpty }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoading && hasMore else { return }
        isLoading = true; defer { isLoading = false }
        let next = page + 1
        do {
            let more = try await fetchPage(next)
            if more.isEmpty { hasMore = false }
            else { videos += more; page = next }
        } catch { hasMore = false }
    }

    private func fetchPage(_ p: Int) async throws -> [Video] {
        switch mode {
        case .trending:
            return try await InvidiousAPI.trending()
        case .search(let query):
            return try await InvidiousAPI.search(query: query, page: p)
        case .subscriptions(let ids):
            guard !ids.isEmpty else { return [] }
            return try await withThrowingTaskGroup(of: [Video].self) { group in
                for id in ids.prefix(5) {
                    group.addTask { (try? await InvidiousAPI.channelVideos(id: id)) ?? [] }
                }
                var all: [Video] = []
                for try await batch in group { all += batch }
                return all.sorted { $0.published > $1.published }
            }
        }
    }
}

struct VideoCard: View {
    let video: Video

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: video.bestThumbnailURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(16/9, contentMode: .fill)
                    default:
                        Rectangle().fill(.secondary.opacity(0.15)).aspectRatio(16/9, contentMode: .fit)
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16/9, contentMode: .fit)
                .clipped()
                .cornerRadius(8)

                let dur = video.formattedDuration()
                if !dur.isEmpty {
                    Text(dur)
                        .font(.caption2).bold()
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.black.opacity(0.75))
                        .foregroundStyle(.white)
                        .cornerRadius(4)
                        .padding(6)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(video.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .foregroundStyle(.primary)
                Text(video.author)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                let meta = [video.formattedViewCount(), video.publishedText]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 2)
        }
    }
}
