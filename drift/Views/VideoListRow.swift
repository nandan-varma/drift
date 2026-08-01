import SwiftUI

struct VideoListRow: View {
    let video: VideoObject
    @Environment(WatchStore.self) private var watchStore

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: video.hqThumbnailURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(16 / 9, contentMode: .fill)
                    default:
                        Rectangle().fill(.secondary.opacity(0.12))
                            .overlay { Image(systemName: "photo").foregroundStyle(.tertiary) }
                    }
                }
                .frame(width: 160, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                let dur = video.formattedDuration()
                if !dur.isEmpty {
                    Text(dur)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 3))
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }
            .overlay(alignment: .topLeading) {
                if video.liveNow {
                    Text("LIVE")
                        .font(.caption2.weight(.bold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 3))
                        .padding(4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let secs = watchStore.progress(for: video.videoId),
                   video.lengthSeconds > 0, secs / Double(video.lengthSeconds) >= 0.9 {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white, Color.secondary.opacity(0.85))
                        .font(.caption).padding(4)
                }
            }
            .overlay(alignment: .bottom) {
                if let secs = watchStore.progress(for: video.videoId), secs > 0, video.lengthSeconds > 0 {
                    GeometryReader { geo in
                        Rectangle().fill(Color.red)
                            .frame(width: max(geo.size.width * min(secs / Double(video.lengthSeconds), 1), 4), height: 3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 3)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(video.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(video.author)
                    .font(.caption).foregroundStyle(.secondary)

                let meta = [video.formattedViewCount(), video.publishedText]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.caption2).foregroundStyle(.tertiary)
                }
            }

            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        Divider()
            .padding(.leading, 172)
    }
}
