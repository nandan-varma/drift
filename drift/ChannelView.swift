import SwiftUI

struct ChannelView: View {
    let channelId: String
    @Environment(SubscriptionStore.self) private var store

    @State private var channel: Channel?
    @State private var videos: [Video] = []
    @State private var isLoading = true
    @State private var page = 1
    @State private var hasMore = true

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 320))]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Banner
                if let bannerURL = channel?.bannerURL {
                    AsyncImage(url: bannerURL) { phase in
                        if case .success(let img) = phase {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Color.secondary.opacity(0.15)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .clipped()
                }

                // Channel header
                if let ch = channel {
                    HStack(alignment: .top, spacing: 16) {
                        AsyncImage(url: ch.thumbnailURL) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.circle.fill")
                                    .font(.system(size: 56))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 72, height: 72)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 4) {
                            Text(ch.author).font(.title2.bold())
                            if !ch.subCountText.isEmpty {
                                Text(ch.subCountText).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        if store.isSubscribed(channelId) {
                            Button("Subscribed") { store.toggle(id: channelId, name: ch.author) }
                                .buttonStyle(.bordered)
                        } else {
                            Button("Subscribe") { store.toggle(id: channelId, name: ch.author) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding()
                } else if isLoading {
                    ProgressView().frame(maxWidth: .infinity).padding()
                }

                Divider()

                // Videos grid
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
        .navigationTitle(channel?.author ?? "Channel")
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        async let ch = InvidiousAPI.channel(id: channelId)
        async let vids = InvidiousAPI.channelVideos(id: channelId, page: 1)
        channel = try? await ch
        let loaded = (try? await vids) ?? []
        // Use latestVideos from channel if direct fetch fails
        videos = loaded.isEmpty ? (channel?.latestVideos ?? []) : loaded
        hasMore = !loaded.isEmpty
        isLoading = false
    }

    private func loadMore() async {
        guard hasMore && !isLoading else { return }
        let next = page + 1
        if let more = try? await InvidiousAPI.channelVideos(id: channelId, page: next), !more.isEmpty {
            videos += more
            page = next
        } else {
            hasMore = false
        }
    }
}
