import AVKit
import SwiftUI

struct VideoPlayerPane: View {
    let videoId: String
    let player: AVPlayer?
    let isLoadingStream: Bool
    let streamError: String?
    let video: VideoDetail?
    let controller: PlayerController
    let videoGravity: AVLayerVideoGravity
    let captionCues: [VTTCue]
    @Binding var hoverTime: Double?
    @Binding var resumedFrom: Double?
    @Binding var showStats: Bool

    var body: some View {
        ZStack {
            Color.black
            if let player {
                NativeVideoPlayer(
                    player: player,
                    controller: controller,
                    videoGravity: videoGravity,
                    overlayContent: PlayerOverlayContainer {
                        if let t = hoverTime, let sbs = video?.storyboards, !sbs.isEmpty {
                            OverlayRegion(alignment: .bottom) {
                                StoryboardThumbnailView(
                                    storyboards: sbs,
                                    time: t,
                                    videoDuration: Double(video?.lengthSeconds ?? 0)
                                )
                                .padding(.bottom, 44)
                            }
                        }
                        if !(video?.storyboards ?? []).isEmpty {
                            GeometryReader { geo in
                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(height: 44)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                                    .onContinuousHover { phase in
                                        switch phase {
                                        case .active(let point):
                                            let fraction = point.x / geo.size.width
                                            let time = fraction * Double(video?.lengthSeconds ?? 0)
                                            hoverTime = time
                                        case .ended:
                                            hoverTime = nil
                                        }
                                    }
                            }
                        }
                        if !captionCues.isEmpty {
                            OverlayRegion(alignment: .bottom) {
                                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                                    CaptionOverlayView(
                                        cues: captionCues,
                                        currentTime: player.currentTime().seconds
                                    )
                                }
                            }
                        }
                        if showStats {
                            OverlayRegion(alignment: .topTrailing) {
                                StatsOverlayView(player: player)
                                    .padding(8)
                            }
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .coordinateSpace(name: PlayerCoordinateSpace.playerFrame.rawValue)
            } else if isLoadingStream {
                ZStack {
                    AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill().clipped().blur(radius: 16)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 10) {
                        ProgressView().tint(.white).scaleEffect(1.4)
                        if let v = video {
                            Text(v.title).font(.caption).foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1).frame(maxWidth: 280)
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "play.slash").font(.system(size: 40)).foregroundStyle(.white.opacity(0.7))
                    Text(streamError ?? "Playback failed")
                        .foregroundStyle(.white.opacity(0.8)).font(.callout)
                        .multilineTextAlignment(.center).frame(maxWidth: 300)
                    if let url = URL(string: "https://youtu.be/\(videoId)") {
                        Link("Open on YouTube", destination: url)
                            .font(.caption).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16 / 9, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            if video?.liveNow == true {
                Text("LIVE")
                    .font(.caption.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                    .padding(10)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let t = resumedFrom {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("Resumed from \(formatDuration(Int(t)))")
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: resumedFrom != nil)
    }
}
