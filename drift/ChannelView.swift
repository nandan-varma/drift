import SwiftUI

struct ChannelView: View {
    let channelId: String
    @Environment(SubscriptionStore.self) private var store

    @State private var channel: Channel?
    @State private var videos: [Video] = []
    @State private var isLoading = true
    @State private var hasMore = true
    @State private var page = 1
    @State private var descriptionExpanded = false

    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 420))]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                bannerHeader
                if !videos.isEmpty || !isLoading {
                    videosSection
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                }
            }
        }
        .navigationTitle(channel?.author ?? "Channel")
        .task { await load() }
    }

    // MARK: - Banner + header

    private var bannerHeader: some View {
        ZStack(alignment: .bottomLeading) {
            // Banner or gradient fallback
            Group {
                if let bannerURL = channel?.bannerURL {
                    AsyncImage(url: bannerURL) { phase in
                        if case .success(let img) = phase {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            bannerPlaceholder
                        }
                    }
                } else {
                    bannerPlaceholder
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: channel?.bannerURL != nil ? 180 : 80)
            .clipped()
        }
        .overlay(alignment: .bottom) {
            // Fade gradient so avatar is readable over banner
            LinearGradient(colors: [.clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                .frame(height: 60)
        }
        // Channel info row below banner — avatar overlaps into banner via negative top padding
        .padding(.bottom, 52)  // space for avatar overlap
        .overlay(alignment: .bottomLeading) {
            channelInfoRow.offset(y: 44)
        }
    }

    private var bannerPlaceholder: some View {
        // Deterministic gradient per channel
        let palette: [(Color, Color)] = [
            (.blue, .purple), (.teal, .green), (.orange, .red),
            (.indigo, .blue), (.mint, .teal), (.pink, .orange)
        ]
        let hash = abs(channelId.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        let (c1, c2) = palette[hash % palette.count]
        return LinearGradient(colors: [c1.opacity(0.8), c2.opacity(0.6)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var channelInfoRow: some View {
        HStack(alignment: .bottom, spacing: 14) {
            // Avatar — overlaps banner
            AsyncImage(url: channel?.thumbnailURL) { phase in
                if case .success(let img) = phase {
                    img.resizable().scaledToFill()
                } else {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.secondary)
                        .frame(width: 72, height: 72)
                        .background(.ultraThickMaterial)
                }
            }
            .frame(width: 72, height: 72)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color(NSColor.windowBackgroundColor), lineWidth: 3))
            .shadow(radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                if let ch = channel {
                    Text(ch.author).font(.title2.bold()).lineLimit(1)
                    if !ch.subCountText.isEmpty {
                        Text(ch.subCountText).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            if let ch = channel {
                if store.isSubscribed(channelId) {
                    Button("Subscribed") {
                        withAnimation(.spring(duration: 0.25)) {
                            store.toggle(id: channelId, name: ch.author, thumbnailURL: channel?.thumbnailURL?.absoluteString ?? "")
                        }
                    }
                    .buttonStyle(.bordered)
                    .padding(.bottom, 4)
                } else {
                    Button("Subscribe") {
                        withAnimation(.spring(duration: 0.25)) {
                            store.toggle(id: channelId, name: ch.author, thumbnailURL: channel?.thumbnailURL?.absoluteString ?? "")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.bottom, 4)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Videos section

    private var videosSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Optional channel description
            if let ch = channel, !ch.description.isEmpty {
                DisclosureGroup(isExpanded: $descriptionExpanded) {
                    Text(ch.description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                } label: {
                    Text("About").font(.subheadline.weight(.semibold))
                }
                .padding()

                Divider()
            }

            // Videos grid header
            HStack {
                Text("Videos")
                    .font(.headline)
                if !videos.isEmpty {
                    Text("\(videos.count)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
            }
            .padding(.horizontal)
            .padding(.top, 16)
            .padding(.bottom, 8)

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
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    // MARK: - Data loading

    private func load() async {
        isLoading = true
        async let ch = InvidiousAPI.channel(id: channelId)
        async let vids = InvidiousAPI.channelVideos(id: channelId, page: 1)
        channel = try? await ch
        let loaded = (try? await vids) ?? []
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
