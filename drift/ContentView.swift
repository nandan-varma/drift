import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home"
    case subscriptions = "Subscriptions"
    case watchLater = "Watch Later"
    case history = "History"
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
        if sidebar == .watchLater { return .watchLater }
        if sidebar == .history { return .history }
        return .trending
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $sidebar) {
                Section {
                    Label("Home", systemImage: "house").tag(SidebarItem.home)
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
                                    initialsCircle(ch.name)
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
