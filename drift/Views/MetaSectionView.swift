import AVKit
import SwiftUI

struct MetaSectionView: View {
    @Environment(SubscriptionStore.self) private var store

    let preview: VideoPreview?
    let video: VideoDetail?
    let channel: ChannelDetail?
    let isLoadingMeta: Bool
    let videoLoadError: String?
    let youtubeURL: URL?
    @Binding var descriptionExpanded: Bool
    @Binding var playbackRate: Float
    @Binding var selectedQuality: String
    @Binding var isLooping: Bool
    @Binding var videoGravity: AVLayerVideoGravity
    @Binding var showStats: Bool
    @Binding var sleepTimerRemaining: Int?
    @Binding var downloadState: DownloadState
    let playerAvailable: Bool
    let onRetry: () -> Void
    let onToggleCaptions: () -> Void
    let onSwitchQuality: (String) -> Void
    let onStartSleepTimer: (Int) -> Void
    let onCancelSleepTimer: () -> Void
    let onSleepUntilEnd: () -> Void
    let onStartDownload: () -> Void
    let onRetryDownload: () -> Void

    private let speeds: [Float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isLoadingMeta {
                previewHeader
                HStack {
                    ProgressView()
                    Text(preview == nil ? "Loading…" : "Loading details…").foregroundStyle(.secondary).font(.callout)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal).padding(.bottom, 12)
                .padding(.top, preview == nil ? 12 : 0)
            } else if let video {
                Text(video.title)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal).padding(.top, 12).padding(.bottom, 10)

                HStack(spacing: 10) {
                    NavigationLink(value: NavDestination.channel(video.authorId)) {
                        HStack(spacing: 10) {
                            AsyncImage(url: channel?.thumbnailURL ?? video.authorThumbnailURL) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFill()
                                } else {
                                    Image(systemName: "person.circle.fill")
                                        .font(.title2).foregroundStyle(.quaternary)
                                }
                            }
                            .frame(width: 36, height: 36).clipShape(Circle())

                            VStack(alignment: .leading, spacing: 1) {
                                Text(video.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                                if let sub = channel?.subCountText, !sub.isEmpty {
                                    Text(sub).font(.caption).foregroundStyle(.secondary)
                                } else if !video.subCountText.isEmpty {
                                    Text(video.subCountText).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    let thumbStr = (channel?.thumbnailURL ?? video.authorThumbnailURL)?.absoluteString ?? ""
                    if store.isSubscribed(video.authorId) {
                        Button("Subscribed") {
                            withAnimation { store.toggle(id: video.authorId, name: video.author, thumbnailURL: thumbStr) }
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    } else {
                        Button("Subscribe") {
                            withAnimation { store.toggle(id: video.authorId, name: video.author, thumbnailURL: thumbStr) }
                        }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                .padding(.horizontal)

                let meta = [video.formattedViewCount(), video.publishedText,
                            video.likeCount > 0 ? formatCount(video.likeCount) + " likes" : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal).padding(.top, 6)
                }

                controlsRow.padding(.top, 10)

                if !video.description.isEmpty {
                    DisclosureGroup(isExpanded: $descriptionExpanded) {
                        Text(video.description)
                            .font(.callout).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 6)
                    } label: {
                        Text("Description").font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                }

                if !video.musicTracks.isEmpty {
                    Divider().padding(.horizontal)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Music", systemImage: "music.note").font(.subheadline.weight(.semibold))
                        ForEach(video.musicTracks.indices, id: \.self) { index in
                            let track = video.musicTracks[index]
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.song.isEmpty ? track.artist : track.song)
                                    .font(.caption.weight(.medium)).lineLimit(1)
                                let detail = [track.song.isEmpty ? "" : track.artist, track.album]
                                    .filter { !$0.isEmpty }.joined(separator: " · ")
                                if !detail.isEmpty {
                                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                }
            } else if preview != nil {
                previewHeader
                VStack(alignment: .leading, spacing: 8) {
                    Label("Could not load full video details", systemImage: "wifi.exclamationmark")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    if let err = videoLoadError {
                        Text(err).foregroundStyle(.tertiary).font(.caption)
                    }
                    Button("Retry", action: onRetry)
                        .buttonStyle(.borderedProminent).controlSize(.small)
                }
                .padding(.horizontal).padding(.bottom, 12)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Could not reach any Invidious instance", systemImage: "wifi.exclamationmark")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    if let err = videoLoadError {
                        Text(err).foregroundStyle(.tertiary).font(.caption)
                    }
                    HStack(spacing: 12) {
                        Button("Retry", action: onRetry)
                            .buttonStyle(.borderedProminent).controlSize(.small)
                        Text("or set a working instance in Settings")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var previewHeader: some View {
        Group {
            if let preview {
                Text(preview.title)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal).padding(.top, 12).padding(.bottom, 10)

                if preview.authorId.isEmpty {
                    Text(preview.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                        .padding(.horizontal).padding(.bottom, 10)
                } else {
                    NavigationLink(value: NavDestination.channel(preview.authorId)) {
                        Text(preview.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal).padding(.bottom, 10)
                }
            }
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(speeds, id: \.self) { speed in
                    Button {
                        playbackRate = speed
                    } label: {
                        if speed == playbackRate {
                            Label(speedLabel(speed), systemImage: "checkmark")
                        } else {
                            Text(speedLabel(speed))
                        }
                    }
                }
            } label: {
                Label(speedLabel(playbackRate), systemImage: "speedometer")
            }
            .disabled(!playerAvailable)

            Button(action: onToggleCaptions) {
                Image(systemName: AppSettings.shared.captionsEnabled ? "captions.bubble.fill" : "captions.bubble")
            }
            .tint(AppSettings.shared.captionsEnabled ? Color.accentColor : nil)
            .help(AppSettings.shared.captionsEnabled ? "Captions: on" : "Captions: off")

            moreMenu

            Spacer()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal)
    }

    private var moreMenu: some View {
        Menu {
            if let youtubeURL {
                ShareLink(item: youtubeURL) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
            downloadMenuItem
            if let youtubeURL {
                Button {
                    NSWorkspace.shared.open(youtubeURL)
                } label: {
                    Label("Open in Browser", systemImage: "safari")
                }
            }

            Divider()

            Toggle(isOn: $isLooping) {
                Label("Loop", systemImage: "repeat")
            }

            Menu {
                ForEach(YtDlpBridge.qualityFormats, id: \.id) { quality in
                    Button {
                        onSwitchQuality(quality.id)
                    } label: {
                        if quality.id == selectedQuality {
                            Label(quality.label, systemImage: "checkmark")
                        } else {
                            Text(quality.label)
                        }
                    }
                }
            } label: {
                Label("Quality", systemImage: "slider.horizontal.3")
            }
            .disabled(!playerAvailable)

            Toggle(isOn: Binding(
                get: { videoGravity == .resizeAspectFill },
                set: { videoGravity = $0 ? .resizeAspectFill : .resizeAspect }
            )) {
                Label("Fill Screen", systemImage: "rectangle.arrowtriangle.2.outward")
            }

            Toggle(isOn: $showStats) {
                Label("Playback Stats", systemImage: "chart.bar")
            }

            Divider()

            Menu {
                Button("Off") { onCancelSleepTimer() }
                Button("15 minutes") { onStartSleepTimer(15 * 60) }
                Button("30 minutes") { onStartSleepTimer(30 * 60) }
                Button("60 minutes") { onStartSleepTimer(60 * 60) }
                if let dur = video?.lengthSeconds {
                    Button("End of video") { onSleepUntilEnd() }
                        .disabled(dur <= 0)
                }
            } label: {
                Label(
                    sleepTimerRemaining.map { "Sleep timer (\(formatDuration($0)))" } ?? "Sleep Timer",
                    systemImage: "timer"
                )
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    @ViewBuilder
    private var downloadMenuItem: some View {
        switch downloadState {
        case .idle:
            Button(action: onStartDownload) {
                Label("Download", systemImage: "arrow.down.circle")
            }
        case .downloading:
            Label("Downloading…", systemImage: "arrow.down.circle")
        case .done(let fileURL):
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            } label: {
                Label("Show in Finder", systemImage: "checkmark.circle.fill")
            }
        case .failed:
            Button(action: onRetryDownload) {
                Label("Retry Download", systemImage: "exclamationmark.circle")
            }
        }
    }
}
