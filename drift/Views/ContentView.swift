import SwiftUI
import AVKit

// MARK: - Mini player state (singleton, transferred from VideoView on navigate-away)

@Observable final class MiniPlayerState {
    static let shared = MiniPlayerState()
    private(set) var player: AVPlayer?
    private(set) var title: String = ""
    private(set) var videoId: String = ""
    private(set) var thumbnailURL: URL?
    private var timeObservers: [Any] = []
    private var ncObservers: [Any] = []

    func activate(player: AVPlayer, title: String, videoId: String,
                  thumbnailURL: URL?, timeObservers: [Any], ncObservers: [Any]) {
        self.player = player; self.title = title; self.videoId = videoId
        self.thumbnailURL = thumbnailURL
        self.timeObservers = timeObservers; self.ncObservers = ncObservers
    }

    func reclaim() -> AVPlayer? {
        guard let p = player else { return nil }
        for obs in timeObservers { p.removeTimeObserver(obs) }
        for obs in ncObservers   { NotificationCenter.default.removeObserver(obs) }
        player = nil; title = ""; videoId = ""; thumbnailURL = nil
        timeObservers = []; ncObservers = []
        return p
    }

    func deactivate() {
        if let p = player {
            p.pause()
            for obs in timeObservers { p.removeTimeObserver(obs) }
            for obs in ncObservers   { NotificationCenter.default.removeObserver(obs) }
        }
        player = nil; title = ""; videoId = ""; thumbnailURL = nil
        timeObservers = []; ncObservers = []
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home"
    case popular = "Popular"
    case subscriptions = "Subscriptions"
    case watchLater = "Watch Later"
    case history = "History"
    var id: String { rawValue }
}

struct ContentView: View {
    @Environment(SubscriptionStore.self) private var store
    @Environment(\.apiClient) private var api
    @State private var miniPlayer = MiniPlayerState.shared
    @State private var sidebar: SidebarItem? = .home
    @State private var searchQuery = ""
    @State private var committedQuery = ""
    @State private var navPath: [NavDestination] = []
    @State private var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "drift.recentSearches") ?? []
    @State private var suggestions: [String] = []
    @State private var suggestionTask: Task<Void, Never>?

    /// If `query` is a YouTube video link, navigates straight to that video and resets the
    /// search field instead of running a text search. Returns whether it handled the query.
    private func openIfYouTubeLink(_ query: String) -> Bool {
        guard let videoId = youTubeVideoId(from: query) else { return false }
        suggestionTask?.cancel()
        searchQuery = ""
        committedQuery = ""
        sidebar = nil
        navPath = [.video(id: videoId)]
        return true
    }

    private var feedMode: FeedMode {
        if !committedQuery.isEmpty { return .search(committedQuery) }
        if sidebar == .popular { return .popular }
        if sidebar == .subscriptions { return .subscriptions(store.channels.map(\.channelId)) }
        if sidebar == .watchLater { return .watchLater }
        if sidebar == .history { return .history }
        return .trending
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $sidebar) {
                Section {
                    Label("Home", systemImage: "house").tag(SidebarItem.home)
                    if AppSettings.shared.showPopularFeed {
                        Label("Popular", systemImage: "flame").tag(SidebarItem.popular)
                    }
                    Label("Subscriptions", systemImage: "person.2").tag(SidebarItem.subscriptions)
                }

                Section("Library") {
                    Label("Watch Later", systemImage: "bookmark").tag(SidebarItem.watchLater)
                    Label("History", systemImage: "clock.arrow.circlepath").tag(SidebarItem.history)
                }

                if !store.channels.isEmpty {
                    Section("Subscribed") {
                        ForEach(store.channels) { ch in
                            Button {
                                sidebar = nil
                                navPath = [.channel(ch.channelId)]
                            } label: {
                                HStack(spacing: 8) {
                                    if let url = ch.thumbnailURL {
                                        AsyncImage(url: url) { phase in
                                            if case .success(let img) = phase {
                                                img.resizable().scaledToFill()
                                            } else {
                                                initialsCircle(ch.name)
                                            }
                                        }
                                        .frame(width: 20, height: 20)
                                        .clipShape(Circle())
                                    } else {
                                        initialsCircle(ch.name)
                                    }
                                    Text(ch.name).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("drift")
        } detail: {
            NavigationStack(path: $navPath) {
                FeedView(mode: feedMode)
                    .navigationDestination(for: NavDestination.self) { dest in
                        switch dest {
                        case .video(let id, let preview): VideoView(videoId: id, preview: preview)
                        case .channel(let id): ChannelView(channelId: id)
                        }
                    }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search YouTube")
        .searchSuggestions {
            if searchQuery.isEmpty {
                ForEach(recentSearches.prefix(10), id: \.self) { s in
                    Label(s, systemImage: "clock").searchCompletion(s)
                }
                if !recentSearches.isEmpty {
                    Divider()
                    Button(role: .destructive) {
                        recentSearches = []
                        UserDefaults.standard.removeObject(forKey: "drift.recentSearches")
                    } label: {
                        Label("Clear Recent Searches", systemImage: "trash")
                    }
                }
            } else {
                ForEach(suggestions, id: \.self) { s in
                    Label(s, systemImage: "magnifyingglass").searchCompletion(s)
                }
            }
        }
        .onSubmit(of: .search) {
            guard !searchQuery.isEmpty else { return }
            if openIfYouTubeLink(searchQuery) { return }
            committedQuery = searchQuery
            navPath = []
            var r = recentSearches.filter { $0 != searchQuery }
            r.insert(searchQuery, at: 0)
            recentSearches = Array(r.prefix(20))
            UserDefaults.standard.set(recentSearches, forKey: "drift.recentSearches")
        }
        .onChange(of: searchQuery) {
            suggestions = []
            suggestionTask?.cancel()
            if searchQuery.isEmpty { committedQuery = ""; return }
            if openIfYouTubeLink(searchQuery) { return }
            let q = searchQuery
            suggestionTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                if let s = try? await api.searchSuggestions(query: q) {
                    await MainActor.run { suggestions = s }
                }
            }
        }
        .onChange(of: sidebar) {
            navPath = []
            committedQuery = ""
            searchQuery = ""
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if miniPlayer.player != nil {
                MiniPlayerBar(miniPlayer: miniPlayer) {
                    navPath.append(.video(id: miniPlayer.videoId, preview: VideoPreview(title: miniPlayer.title, author: "", authorId: "")))
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: miniPlayer.player != nil)
    }
}

private struct MiniPlayerBar: View {
    let miniPlayer: MiniPlayerState
    let onNavigate: () -> Void
    @State private var isPlaying = true

    var body: some View {
        HStack(spacing: 10) {
            if let url = miniPlayer.thumbnailURL {
                AsyncImage(url: url) { phase in
                    if case .success(let img) = phase { img.resizable().scaledToFill() }
                    else { Color.secondary.opacity(0.15) }
                }
                .frame(width: 56, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            Button(action: onNavigate) {
                Text(miniPlayer.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button {
                if isPlaying { miniPlayer.player?.pause() } else { miniPlayer.player?.play() }
                isPlaying.toggle()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 20)
            }
            .buttonStyle(.plain)

            Button { miniPlayer.deactivate() } label: {
                Image(systemName: "xmark").font(.caption)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
        .onAppear { isPlaying = miniPlayer.player?.timeControlStatus != .paused }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayer.rateDidChangeNotification)) { _ in
            isPlaying = miniPlayer.player?.timeControlStatus != .paused
        }
    }
}

private func initialsCircle(_ name: String) -> some View {
    let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .green, .red]
    let hash = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
    let color = palette[abs(hash) % palette.count]
    let initial = String(name.first ?? "?").uppercased()
    return Text(initial)
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: 20, height: 20)
        .background(color)
        .clipShape(Circle())
}
