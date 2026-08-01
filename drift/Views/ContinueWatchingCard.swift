import SwiftUI

struct ContinueWatchingCard: View {
    let entry: WatchEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottom) {
                AsyncImage(url: entry.asVideo.bestThumbnailURL) { phase in
                    if case .success(let img) = phase {
                        img.resizable().aspectRatio(16 / 9, contentMode: .fill)
                    } else {
                        Rectangle().fill(.secondary.opacity(0.15))
                            .overlay { Image(systemName: "play.rectangle").foregroundStyle(.quaternary) }
                    }
                }
                .frame(width: 220, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Rectangle().fill(Color.red)
                    .frame(width: max(220 * entry.progressFraction, entry.progressSeconds > 0 ? 4 : 0), height: 4)
                    .frame(width: 220, height: 4, alignment: .leading)
            }
            .frame(width: 220, height: 124)

            Text(entry.title)
                .font(.caption.weight(.medium))
                .lineLimit(2)
                .frame(width: 220, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.author)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: 220)
    }
}
