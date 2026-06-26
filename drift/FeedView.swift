import SwiftUI
import AppKit

// MARK: - Feed view

struct FeedView: View {
    let mode: FeedMode
    @Environment(SubscriptionStore.self) private var store
    @Environment(WatchStore.self) private var watchStore

    @State private var videos: [Video] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true
    @State private var viewMode: ViewMode = AppSettings.shared.defaultViewMode == "list" ? .list : .grid

    enum ViewMode { case grid, list }

    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 420))]

    private var isLocalMode: Bool {
        mode == .history || mode == .watchLater
    }

    private var displayVideos: [Video] {
        switch mode {
        case .history:   return watchStore.history.map { $0.asVideo }
        case .watchLater: return watchStore.watchLater.map { $0.asVideo }
        default:         return videos
        }
    }

    private var navTitle: String {
        switch mode {
        case .trending:        return "Home"
        case .search(let q):   return "\"\(q)\""
        case .subscriptions:   return "Subscriptions"
        case .history:         return "History"
        case .watchLater:      return "Watch Later"
        }
    }

    var body: some View {
        Group {
            if isLoading && displayVideos.isEmpty {
                ProgressView("Loading…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let e = error, displayVideos.isEmpty {
                errorState(e)
            } else if displayVideos.isEmpty && !isLoading {
                emptyState
            } else {
                ScrollView {
                    if viewMode == .grid {
                        LazyVGrid(columns: columns, spacing: 20) {
                            videoItems
                        }
                        .padding()
                    } else {
                        LazyVStack(spacing: 0) {
                            videoItems
                            Spacer(minLength: 16)
                        }
                        .padding(.horizontal)
                    }
                }
            }
        }
        .navigationTitle(navTitle)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewMode = viewMode == .grid ? .list : .grid
                    }
                } label: {
                    Label(
                        viewMode == .grid ? "List View" : "Grid View",
                        systemImage: viewMode == .grid ? "list.bullet" : "square.grid.2x2"
                    )
                }
                .help(viewMode == .grid ? "Switch to list view" : "Switch to grid view")

                Button {
                    Task { await loadInitial() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(isLoading || isLocalMode)
                .help("Refresh  ⌘R")
            }
        }
        .task(id: mode) { await loadInitial() }
    }

    // MARK: - Video items

    @ViewBuilder
    private var videoItems: some View {
        ForEach(displayVideos) { video in
            NavigationLink(value: NavDestination.video(video.videoId)) {
                if viewMode == .grid {
                    VideoCard(video: video)
                } else {
                    VideoListRow(video: video)
                }
            }
            .buttonStyle(.plain)
            .contextMenu { videoContextMenu(for: video) }
        }

        if hasMore && !isLocalMode {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding()
                .onAppear { Task { await loadMore() } }
        }
    }

    // MARK: - Context menu

    @ViewBuilder
    private func videoContextMenu(for video: Video) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("https://youtu.be/\(video.videoId)", forType: .string)
        } label: {
            Label("Copy YouTube Link", systemImage: "link")
        }

        Button {
            if let url = URL(string: "https://youtu.be/\(video.videoId)") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            Label("Open in YouTube", systemImage: "safari")
        }

        Divider()

        if watchStore.isInWatchLater(video.videoId) {
            Button {
                watchStore.removeFromWatchLater(video.videoId)
            } label: {
                Label("Remove from Watch Later", systemImage: "bookmark.slash")
            }
        } else {
            Button {
                watchStore.addToWatchLater(video)
            } label: {
                Label("Add to Watch Later", systemImage: "bookmark")
            }
        }

        if watchStore.isWatched(video.videoId) {
            Divider()
            Button(role: .destructive) {
                watchStore.removeFromHistory(video.videoId)
            } label: {
                Label("Remove from History", systemImage: "trash")
            }
        }
    }

    // MARK: - Empty / error states

    @ViewBuilder
    private func errorState(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 48)).foregroundStyle(.secondary)
            Text("Couldn't load videos")
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 360)
            Button {
                Task { await loadInitial() }
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var emptyState: some View {
        switch mode {
        case .subscriptions:
            VStack(spacing: 16) {
                Image(systemName: "person.2.slash").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("No subscriptions yet").font(.title3.weight(.semibold))
                Text("Browse channels and subscribe to see their latest videos here.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 320)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .search(let q):
            VStack(spacing: 16) {
                Image(systemName: "magnifyingglass").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("No results for \"\(q)\"").font(.title3.weight(.semibold))
                Text("Try a different search term.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .history:
            VStack(spacing: 16) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("No watch history").font(.title3.weight(.semibold))
                Text("Videos you watch will appear here.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .watchLater:
            VStack(spacing: 16) {
                Image(systemName: "bookmark").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("Watch Later is empty").font(.title3.weight(.semibold))
                Text("Right-click any video to add it to Watch Later.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            VStack(spacing: 16) {
                Image(systemName: "house").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("Nothing here").font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Data loading

    private func loadInitial() async {
        guard !isLocalMode else { return }
        videos = []; page = 1; hasMore = true; error = nil
        isLoading = true; defer { isLoading = false }
        do {
            let result = try await fetchPage(1)
            videos = result
            switch mode {
            case .trending: hasMore = false
            default: hasMore = !result.isEmpty
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoading && hasMore && !isLocalMode else { return }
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
                for id in ids.prefix(8) {
                    group.addTask { (try? await InvidiousAPI.channelVideos(id: id)) ?? [] }
                }
                var all: [Video] = []
                for try await batch in group { all += batch }
                return all.sorted { $0.published > $1.published }
            }
        case .history, .watchLater:
            return []
        }
    }
}

// MARK: - Video card (grid)

struct VideoCard: View {
    let video: Video
    @Environment(WatchStore.self) private var watchStore
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            thumbnailView
            metaView
        }
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .shadow(color: .black.opacity(isHovered ? 0.12 : 0), radius: 12, y: 4)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .padding(.bottom, 4)
    }

    private var thumbnailView: some View {
        AsyncImage(url: video.bestThumbnailURL) { phase in
            switch phase {
            case .success(let img):
                img.resizable().aspectRatio(16/9, contentMode: .fill)
            default:
                Rectangle().fill(.secondary.opacity(0.12))
                    .overlay { Image(systemName: "photo").foregroundStyle(.tertiary) }
                    .aspectRatio(16/9, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16/9, contentMode: .fit)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .bottomTrailing) {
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
        .overlay(alignment: .bottom) {
            progressBar
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if let secs = watchStore.progress(for: video.videoId), video.lengthSeconds > 0 {
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.red)
                    .frame(width: geo.size.width * min(secs / Double(video.lengthSeconds), 1), height: 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 3)
        }
    }

    private var metaView: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(video.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text(video.author)
                .font(.caption).foregroundStyle(.secondary)

            let meta = [video.formattedViewCount(), video.publishedText]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            if !meta.isEmpty {
                Text(meta).font(.caption).foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - Video list row

struct VideoListRow: View {
    let video: Video
    @Environment(WatchStore.self) private var watchStore

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: video.bestThumbnailURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(16/9, contentMode: .fill)
                    default:
                        Rectangle().fill(.secondary.opacity(0.12))
                            .overlay { Image(systemName: "photo").foregroundStyle(.tertiary) }
                    }
                }
                .frame(width: 160, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                let dur = video.formattedDuration()
                if !dur.isEmpty {
                    Text(dur)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 3))
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }
            .overlay(alignment: .bottom) {
                if let secs = watchStore.progress(for: video.videoId), video.lengthSeconds > 0 {
                    GeometryReader { geo in
                        Rectangle().fill(Color.red)
                            .frame(width: geo.size.width * min(secs / Double(video.lengthSeconds), 1), height: 3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 3)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(video.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(video.author)
                    .font(.caption).foregroundStyle(.secondary)

                let meta = [video.formattedViewCount(), video.publishedText]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption2).foregroundStyle(.tertiary)
                }
            }

            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        Divider()
            .padding(.leading, 172)
    }
}
