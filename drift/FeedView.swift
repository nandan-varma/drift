import SwiftUI

struct FeedView: View {
    let mode: FeedMode
    @Environment(SubscriptionStore.self) private var store

    @State private var videos: [Video] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true

    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 420))]

    private var navTitle: String {
        switch mode {
        case .trending: "Home"
        case .search(let q): "\"\(q)\""
        case .subscriptions: "Subscriptions"
        }
    }

    var body: some View {
        Group {
            if isLoading && videos.isEmpty {
                ProgressView("Loading…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let e = error, videos.isEmpty {
                errorState(e)
            } else if videos.isEmpty && !isLoading {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(videos) { video in
                            NavigationLink(value: NavDestination.video(video.videoId)) {
                                VideoCard(video: video)
                            }
                            .buttonStyle(.plain)
                        }
                        if hasMore {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding()
                                .onAppear { Task { await loadMore() } }
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle(navTitle)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await loadInitial() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(isLoading)
            }
        }
        .task(id: mode) { await loadInitial() }
    }

    @ViewBuilder
    private func errorState(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Couldn't load videos")
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button {
                Task { await loadInitial() }
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var emptyState: some View {
        switch mode {
        case .subscriptions:
            VStack(spacing: 16) {
                Image(systemName: "person.2.slash")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("No subscriptions yet")
                    .font(.title3.weight(.semibold))
                Text("Browse channels and subscribe to see their latest videos here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .search(let q):
            VStack(spacing: 16) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("No results for \"\(q)\"")
                    .font(.title3.weight(.semibold))
                Text("Try a different search term.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .trending:
            VStack(spacing: 16) {
                Image(systemName: "house")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                Text("Nothing here")
                    .font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func loadInitial() async {
        videos = []; page = 1; hasMore = true; error = nil
        isLoading = true; defer { isLoading = false }
        do {
            let result = try await fetchPage(1)
            videos = result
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
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: video.bestThumbnailURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(16/9, contentMode: .fill)
                    default:
                        Rectangle()
                            .fill(.secondary.opacity(0.12))
                            .overlay {
                                Image(systemName: "photo")
                                    .foregroundStyle(.tertiary)
                            }
                            .aspectRatio(16/9, contentMode: .fit)
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16/9, contentMode: .fit)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))

                let dur = video.formattedDuration()
                if !dur.isEmpty {
                    Text(dur)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(.white)
                        .padding(6)
                }
            }

            // Metadata
            VStack(alignment: .leading, spacing: 3) {
                Text(video.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(video.author)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                let meta = [video.formattedViewCount(), video.publishedText]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .shadow(color: .black.opacity(isHovered ? 0.12 : 0), radius: 12, y: 4)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .padding(.bottom, 4)
    }
}
