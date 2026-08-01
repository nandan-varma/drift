import SwiftUI

struct VideoCard: View {
    let video: VideoObject
    @Environment(WatchStore.self) private var watchStore
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            thumbnailView
            metaView
        }
        .scaleEffect(isHovered ? 1.025 : 1.0)
        .shadow(color: .black.opacity(isHovered ? 0.12 : 0), radius: 12, y: 4)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .padding(.bottom, 4)
    }

    private var thumbnailView: some View {
        AsyncImage(url: video.cardThumbnailURL) { phase in
            switch phase {
            case .success(let img):
                img.resizable().aspectRatio(16 / 9, contentMode: .fill)
            default:
                Rectangle().fill(.secondary.opacity(0.12))
                    .overlay { Image(systemName: "photo").foregroundStyle(.tertiary) }
                    .aspectRatio(16 / 9, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .bottomTrailing) {
            let dur = video.formattedDuration()
            if !dur.isEmpty {
                Text(dur)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
                    .foregroundStyle(.white)
                    .padding(6)
            }
        }
        .overlay(alignment: .topLeading) {
            if video.liveNow {
                Text("LIVE")
                    .font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                    .padding(6)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let secs = watchStore.progress(for: video.videoId),
               video.lengthSeconds > 0, secs / Double(video.lengthSeconds) >= 0.9 {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white, Color.secondary.opacity(0.85))
                    .font(.callout).padding(6)
            }
        }
        .overlay(alignment: .bottom) {
            progressBar
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if let secs = watchStore.progress(for: video.videoId), secs > 0, video.lengthSeconds > 0 {
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.red)
                    .frame(width: max(geo.size.width * min(secs / Double(video.lengthSeconds), 1), 4), height: 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 3)
        }
    }

    private var metaView: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(video.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text(video.author)
                .font(.caption).foregroundStyle(.secondary)

            let meta = [video.formattedViewCount(), video.publishedText]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            if !meta.isEmpty {
                Text(meta).font(.caption).foregroundStyle(.tertiary)
            }
        }
    }
}
