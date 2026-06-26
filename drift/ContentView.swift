import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home"
    case subscriptions = "Subscriptions"
    var id: String { rawValue }
}

struct ContentView: View {
    @Environment(SubscriptionStore.self) private var store
    @State private var sidebar: SidebarItem? = .home
    @State private var searchQuery = ""
    @State private var committedQuery = ""
    @State private var navPath: [NavDestination] = []

    private var feedMode: FeedMode {
        if !committedQuery.isEmpty { return .search(committedQuery) }
        if sidebar == .subscriptions { return .subscriptions(store.channels.map(\.channelId)) }
        return .trending
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $sidebar) {
                Label("Home", systemImage: "house").tag(SidebarItem.home)
                Label("Subscriptions", systemImage: "person.2").tag(SidebarItem.subscriptions)

                if !store.channels.isEmpty {
                    Section("Subscribed") {
                        ForEach(store.channels) { ch in
                            Button(ch.name) {
                                sidebar = nil
                                navPath = [.channel(ch.channelId)]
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
                        case .video(let id): VideoView(videoId: id)
                        case .channel(let id): ChannelView(channelId: id)
                        }
                    }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search YouTube")
        .onSubmit(of: .search) {
            committedQuery = searchQuery
            navPath = []
        }
        .onChange(of: searchQuery) {
            if searchQuery.isEmpty { committedQuery = "" }
        }
        .onChange(of: sidebar) {
            navPath = []
            committedQuery = ""
            searchQuery = ""
        }
    }
}
