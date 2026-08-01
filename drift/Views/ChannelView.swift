import SwiftUI

struct ChannelView: View {
    let channelId: String
    @Environment(SubscriptionStore.self) private var store
    @Environment(\.apiClient) private var api

    @State private var channel: ChannelDetail?
    @State private var videos: [VideoObject] = []
    @State private var isLoading = true
    @State private var hasMore = true
    @State private var page = 1
    @State private var descriptionExpanded = false
    @State private var loadError: String?

    private let columns = [GridItem(.adaptive(minimum: 280, maximum: 420))]

    var body: some View {
        Group {
            if let err = loadError, videos.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 48)).foregroundStyle(.secondary)
                    Text("Couldn't load channel")
                        .font(.title3.weight(.semibold))
                    Text(err)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 360)
                    Button {
                        Task { await load() }
                    } label: {
                        Label("Try Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        bannerHeader
                        if isLoading && videos.isEmpty {
                            ProgressView().frame(maxWidth: .infinity).padding(40)
                        } else {
                            videosSection
                        }
                    }
                }
            }
        }
        .navigationTitle(channel?.author ?? "Channel")
        .task { await load() }
    }

    // MARK: - Banner + header

    private var bannerHeader: some View {
        ZStack(alignment: .bottomLeading) {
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
            LinearGradient(colors: [.clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                .frame(height: 60)
        }
        .overlay(alignment: .bottomLeading) {
            channelInfoRow.offset(y: 44)
        }
        .padding(.bottom, 52)
    }

    private var bannerPlaceholder: some View {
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
                    NavigationLink(value: NavDestination.video(
                        id: video.videoId,
                        preview: VideoPreview(title: video.title, author: video.author, authorId: video.authorId)
                    )) {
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
        loadError = nil
        do {
            async let ch = api.channel(id: channelId)
            async let vids = api.channelVideos(id: channelId, page: 1, sortBy: .newest)
            channel = try await ch
            let loaded = try await vids
            videos = loaded.videos.isEmpty ? (channel?.latestVideos ?? []) : loaded.videos
            hasMore = loaded.continuation != nil || !loaded.videos.isEmpty
        } catch {
            if videos.isEmpty {
                loadError = error.localizedDescription
            }
        }
        isLoading = false
    }

    private func loadMore() async {
        guard hasMore && !isLoading else { return }
        isLoading = true; defer { isLoading = false }
        let next = page + 1
        if let resp = try? await api.channelVideos(id: channelId, page: next, sortBy: .newest),
           !resp.videos.isEmpty {
            videos += resp.videos
            page = next
            hasMore = resp.continuation != nil
        } else {
            hasMore = false
        }
    }
}
