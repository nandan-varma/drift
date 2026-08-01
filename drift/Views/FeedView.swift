import AppKit
import SwiftUI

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
    // MARK: - Trending category
    @State private var trendingType = AppSettings.shared.trendingType
    // MARK: - Search filters
    @State private var searchSort = AppSettings.shared.searchSortBy
    @State private var searchDuration = AppSettings.shared.searchDurationFilter
    @State private var searchDate = AppSettings.shared.searchDateFilter
    @State private var filterChangeTask: Task<Void, Never>?

    private static let subFeedCache = NSCache<NSString, NSArray>()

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
                                            NavigationLink(value: NavDestination.video(
                                                id: entry.videoId,
                                                preview: VideoPreview(title: entry.title, author: entry.author, authorId: entry.authorId)
                                            )) {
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
            reloadForFilterChange()
        }
        .onChange(of: searchSort) {
            guard case .search = mode else { return }
            reloadForFilterChange()
        }
        .onChange(of: searchDuration) {
            guard case .search = mode else { return }
            reloadForFilterChange()
        }
        .onChange(of: searchDate) {
            guard case .search = mode else { return }
            reloadForFilterChange()
        }
    }

    private func reloadForFilterChange() {
        filterChangeTask?.cancel()
        filterChangeTask = Task { await loadInitial() }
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
            NavigationLink(
                value: NavDestination.video(id: video.videoId, preview: VideoPreview(title: video.title, author: video.author, authorId: video.authorId))
            ) {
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
        case .search(let q):
            emptyPlaceholder(icon: "magnifyingglass", title: "No results for \"\(q)\"",
                             detail: "Try a different search term or clear filters.")
        case .popular:
            emptyPlaceholder(icon: "flame", title: "Popular unavailable",
                             detail: "This Invidious instance doesn't support the popular feed. Try a different instance in Settings.")
        case .subscriptions:
            emptyPlaceholder(icon: "person.2.slash", title: "No subscriptions yet",
                             detail: "Browse channels and subscribe to see their latest videos here.")
        case .history:
            emptyPlaceholder(icon: "clock.arrow.circlepath", title: "No watch history",
                             detail: "Videos you watch will appear here.")
        case .watchLater:
            emptyPlaceholder(icon: "bookmark", title: "Watch Later is empty",
                             detail: "Right-click any video to add it to Watch Later.")
        default:
            emptyPlaceholder(icon: "house", title: "Nothing here", detail: "")
        }
    }

    private func emptyPlaceholder(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 48)).foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            if !detail.isEmpty {
                Text(detail)
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 320)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Data loading

    private func loadInitial() async {
        guard !isLocalMode else { return }
        videos = []; page = 1; hasMore = true; error = nil
        isLoading = true; defer { isLoading = false }
        do {
            let result = try await fetchPage(1)
            guard !Task.isCancelled else { return }
            videos = result
            switch mode {
            case .trending, .popular, .subscriptions: hasMore = false
            default: hasMore = !result.isEmpty
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoading && hasMore && !isLocalMode else { return }
        isLoading = true; defer { isLoading = false }
        let next = page + 1
        do {
            let more = try await fetchPage(next)
            if more.isEmpty { hasMore = false } else { videos += more; page = next }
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
            return try await searchPage(query: query, page: p)
        case .subscriptions(let ids):
            return try await subscriptionFeed(ids: ids, page: p)
        case .history, .watchLater:
            return []
        }
    }

    private func searchPage(query: String, page: Int) async throws -> [VideoObject] {
        let sort = SearchSort(rawValue: searchSort) ?? .relevance
        let dur = searchDuration.isEmpty ? nil : DurationFilter(rawValue: searchDuration)
        let date = searchDate.isEmpty ? nil : DateFilter(rawValue: searchDate)
        let results = try await api.search(query: query, page: page, sort: sort,
                                            duration: dur, date: date,
                                            type: .all, features: [], region: "US")
        return results.compactMap {
            if case .video(let v) = $0 { return v }
            return nil
        }
    }

    private func subscriptionFeed(ids: [String], page: Int) async throws -> [VideoObject] {
        guard !ids.isEmpty else { return [] }
        let cacheKey = ids.joined() as NSString
        if page == 1, let cached = Self.subFeedCache.object(forKey: cacheKey) as? [VideoObject] {
            return cached
        }
        let result = try await withThrowingTaskGroup(of: [VideoObject].self) { group in
            for id in ids.prefix(20) {
                group.addTask {
                    (try? await api.channelVideos(id: id, page: 1, sortBy: .newest).videos) ?? []
                }
            }
            var all: [VideoObject] = []
            for try await batch in group { all += batch }
            var seen = Set<String>()
            let deduped = all.filter { seen.insert($0.videoId).inserted }
            return deduped.sorted { $0.published > $1.published }
        }
        if page == 1 { Self.subFeedCache.setObject(result as NSArray, forKey: cacheKey) }
        return result
    }
}
