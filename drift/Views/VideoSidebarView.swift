import AVKit
import SwiftUI

struct VideoSidebarView: View {
    let chapters: [Chapter]
    let recommendedVideos: [VideoObject]
    let player: AVPlayer?
    let onSeekChapter: (Double) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !chapters.isEmpty {
                    Text("Chapters").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
                    VideoChaptersTimelineView(chapters: chapters, player: player, axis: .vertical, onSeek: onSeekChapter)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44, maxHeight: 260)
                }
                if !recommendedVideos.isEmpty {
                    if !chapters.isEmpty { Divider().padding(.vertical, 12).padding(.horizontal, 14) }
                    RelatedVideosSection(videos: recommendedVideos)
                }
            }
        }
    }
}

struct VideoChaptersTimelineView: View {
    let chapters: [Chapter]
    let player: AVPlayer?
    let axis: Axis
    let onSeek: (Double) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            VideoChaptersView(chapters: chapters, currentChapter: currentChapter, onSeek: onSeek, axis: axis)
        }
    }

    private var currentChapter: Chapter? {
        guard let pos = player?.currentTime().seconds else { return nil }
        return chapters.last(where: { $0.startTime <= pos && $0.endTime > pos })
    }
}
