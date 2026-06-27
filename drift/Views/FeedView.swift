import SwiftUI
import AppKit

// MARK: - Feed view

struct FeedView: View {
    let mode: FeedMode
    @Environment(SubscriptionStore.self) private var store
    @Environment(WatchStore.self) private var watchStore
    @Environment(\.apiClient) private var api

    @State private var videos: [VideoObject] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true
    @State private var viewMode: ViewMode = AppSettings.shared.defaultViewMode == "list" ? .list : .grid

    // Trending category (persists via AppSettings)
    @State private var trendingType = AppSettings.shared.trendingType

    // Search filters (session state; defaults from AppSettings)
    @State private var searchSort = AppSettings.shared.searchSortBy
    @State private var searchDuration = AppSettings.shared.searchDurationFilter
    @State private var searchDate = AppSettings.shared.searchDateFilter

    enum ViewMode { case grid, list }

    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 420))]

    private var isLocalMode: Bool {
        mode == .history || mode == .watchLater
    }

    private var continueWatching: [WatchEntry] {
        let s = AppSettings.shared
        guard case .trending = mode, s.continueWatchingEnabled else { return [] }
        let minFrac = s.continueWatchingMinPct / 100
        let maxFrac = s.continueWatchingMaxPct / 100
        return watchStore.history.filter {
            guard !$0.title.isEmpty else { return false }
            if $0.durationSeconds > 0 {
                return $0.progressFraction > minFrac && $0.progressFraction < maxFrac
            }
            return $0.progressSeconds > 30
        }
    }

    private var hasActiveFilters: Bool {
        !searchDuration.isEmpty || !searchDate.isEmpty || searchSort != "relevance"
    }

    private var displayVideos: [VideoObject] {
        switch mode {
        case .history:    return watchStore.history.filter { !$0.title.isEmpty }.map { $0.asVideo }
        case .watchLater: return watchStore.watchLater.filter { !$0.title.isEmpty }.map { $0.asVideo }
        default:          return videos
        }
    }

    private var navTitle: String {
        switch mode {
        case .trending:        return "Home"
        case .popular:         return "Popular"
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
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !continueWatching.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Continue Watching")
                                    .font(.title3.weight(.semibold))
                                    .padding(.horizontal)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(continueWatching) { entry in
                                            NavigationLink(value: NavDestination.video(entry.videoId)) {
                                                ContinueWatchingCard(entry: entry)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                            .padding(.vertical, 12)
                            Divider().padding(.horizontal)
                        }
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
        }
        .navigationTitle(navTitle)
        .toolbar { toolbarItems }
        .task(id: mode) {
            if case .search = mode {
                searchSort = AppSettings.shared.searchSortBy
                searchDuration = AppSettings.shared.searchDurationFilter
                searchDate = AppSettings.shared.searchDateFilter
            }
            await loadInitial()
        }
        .onChange(of: trendingType) {
            AppSettings.shared.trendingType = trendingType
            guard case .trending = mode else { return }
            Task { await loadInitial() }
        }
        .onChange(of: searchSort) {
            guard case .search = mode else { return }
            Task { await loadInitial() }
        }
        .onChange(of: searchDuration) {
            guard case .search = mode else { return }
            Task { await loadInitial() }
        }
        .onChange(of: searchDate) {
            guard case .search = mode else { return }
            Task { await loadInitial() }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if case .trending = mode {
            ToolbarItem(placement: .principal) {
                Picker("Category", selection: $trendingType) {
                    Text("All").tag("default")
                    Text("Music").tag("music")
                    Text("Gaming").tag("gaming")
                    Text("News").tag("news")
                    Text("Movies").tag("movies")
                }
                .pickerStyle(.segmented)
                .frame(width: 300)
                .disabled(isLoading)
            }
        }

        if case .search = mode {
            ToolbarItem(placement: .automatic) {
                Picker("Sort", selection: $searchSort) {
                    Text("Relevance").tag("relevance")
                    Text("Latest").tag("upload_date")
                    Text("Most Viewed").tag("view_count")
                    Text("Top Rated").tag("rating")
                }
                .pickerStyle(.menu)
                .frame(width: 130)
                .disabled(isLoading)
                .help("Sort results")
            }

            ToolbarItem(placement: .automatic) {
                Menu {
                    Picker("Duration", selection: $searchDuration) {
                        Text("Any Duration").tag("")
                        Text("Short  (< 4 min)").tag("short")
                        Text("Medium  (4–20 min)").tag("medium")
                        Text("Long  (> 20 min)").tag("long")
                    }
                    Divider()
                    Picker("Upload Date", selection: $searchDate) {
                        Text("Any Time").tag("")
                        Text("Last Hour").tag("hour")
                        Text("Today").tag("today")
                        Text("This Week").tag("week")
                        Text("This Month").tag("month")
                        Text("This Year").tag("year")
                    }
                    if hasActiveFilters {
                        Divider()
                        Button("Reset Filters") {
                            searchSort = "relevance"; searchDuration = ""; searchDate = ""
                        }
                    }
                } label: {
                    Label("Filters", systemImage: hasActiveFilters
                          ? "line.3.horizontal.decrease.circle.fill"
                          : "line.3.horizontal.decrease.circle")
                    .foregroundStyle(hasActiveFilters ? Color.accentColor : .primary)
                }
                .disabled(isLoading)
                .help(hasActiveFilters ? "Filters active" : "Filter results")
            }
        }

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
                Task { await api.clearCache(); await loadInitial() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(isLoading || isLocalMode)
            .help("Refresh  ⌘R")
        }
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
    private func videoContextMenu(for video: VideoObject) -> some View {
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
        case .popular:
            VStack(spacing: 16) {
                Image(systemName: "flame").font(.system(size: 48)).foregroundStyle(.secondary)
                Text("Popular unavailable").font(.title3.weight(.semibold))
                Text("This Invidious instance doesn't support the popular feed. Try a different instance in Settings.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 320)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                Text("Try a different search term or clear filters.")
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
            case .trending, .popular: hasMore = false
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

    private func fetchPage(_ p: Int) async throws -> [VideoObject] {
        switch mode {
        case .trending:
            let type = TrendingType(rawValue: trendingType) ?? .default
            return try await api.trending(type: type, region: AppSettings.shared.trendingRegion)
        case .popular:
            return try await api.popular()
        case .search(let query):
            let sort = SearchSort(rawValue: searchSort) ?? .relevance
            let dur = searchDuration.isEmpty ? nil : DurationFilter(rawValue: searchDuration)
            let date = searchDate.isEmpty ? nil : DateFilter(rawValue: searchDate)
            let results = try await api.search(query: query, page: p, sort: sort,
                                                duration: dur, date: date,
                                                type: .all, features: [], region: "US")
            return results.compactMap {
                if case .video(let v) = $0 { return v }
                return nil
            }
        case .subscriptions(let ids):
            guard !ids.isEmpty else { return [] }
            return try await withThrowingTaskGroup(of: [VideoObject].self) { group in
                for id in ids.prefix(20) {
                    group.addTask {
                        (try? await api.channelVideos(id: id, page: 1, sortBy: .newest).videos) ?? []
                    }
                }
                var all: [VideoObject] = []
                for try await batch in group { all += batch }
                return all.sorted { $0.published > $1.published }
            }
        case .history, .watchLater:
            return []
        }
    }
}

// MARK: - Continue Watching card

struct ContinueWatchingCard: View {
    let entry: WatchEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottom) {
                AsyncImage(url: entry.asVideo.bestThumbnailURL) { phase in
                    if case .success(let img) = phase {
                        img.resizable().aspectRatio(16/9, contentMode: .fill)
                    } else {
                        Rectangle().fill(.secondary.opacity(0.15))
                            .overlay { Image(systemName: "play.rectangle").foregroundStyle(.quaternary) }
                    }
                }
                .frame(width: 220, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Rectangle().fill(Color.red)
                    .frame(width: max(220 * entry.progressFraction, entry.progressSeconds > 0 ? 4 : 0), height: 4)
                    .frame(width: 220, height: 4, alignment: .leading)
            }
            .frame(width: 220, height: 124)

            Text(entry.title)
                .font(.caption.weight(.medium))
                .lineLimit(2)
                .frame(width: 220, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.author)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: 220)
    }
}

// MARK: - Video card (grid)

struct VideoCard: View {
    let video: VideoObject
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
        AsyncImage(url: video.cardThumbnailURL) { phase in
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
        .overlay(alignment: .topLeading) {
            if video.liveNow {
                Text("LIVE")
                    .font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                    .padding(6)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let secs = watchStore.progress(for: video.videoId),
               video.lengthSeconds > 0, secs / Double(video.lengthSeconds) >= 0.9 {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white, Color.secondary.opacity(0.85))
                    .font(.callout).padding(6)
            }
        }
        .overlay(alignment: .bottom) {
            progressBar
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if let secs = watchStore.progress(for: video.videoId), secs > 0, video.lengthSeconds > 0 {
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.red)
                    .frame(width: max(geo.size.width * min(secs / Double(video.lengthSeconds), 1), 4), height: 3)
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
    let video: VideoObject
    @Environment(WatchStore.self) private var watchStore

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: video.hqThumbnailURL) { phase in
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
            .overlay(alignment: .topLeading) {
                if video.liveNow {
                    Text("LIVE")
                        .font(.caption2.weight(.bold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 3))
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let secs = watchStore.progress(for: video.videoId),
                   video.lengthSeconds > 0, secs / Double(video.lengthSeconds) >= 0.9 {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white, Color.secondary.opacity(0.85))
                        .font(.caption).padding(4)
                }
            }
            .overlay(alignment: .bottom) {
                if let secs = watchStore.progress(for: video.videoId), secs > 0, video.lengthSeconds > 0 {
                    GeometryReader { geo in
                        Rectangle().fill(Color.red)
                            .frame(width: max(geo.size.width * min(secs / Double(video.lengthSeconds), 1), 4), height: 3)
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
