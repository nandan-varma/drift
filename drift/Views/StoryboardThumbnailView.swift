import SwiftUI

struct StoryboardThumbnailView: View {
    let storyboards: [Storyboard]
    let time: Double
    let videoDuration: Double

    var body: some View {
        if videoDuration > 0, let sb = bestStoryboard,
           let pos = sb.framePosition(at: time),
           let url = sb.sheetURL(index: pos.sheet) {
            AsyncImage(url: url) { phase in
                if case .success(let img) = phase {
                    frameImage(img, from: sb, pos: pos)
                } else {
                    placeholder
                }
            }
            .overlay(alignment: .bottom) {
                Text(formatTimestamp(time))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.6))
                    .cornerRadius(4)
                    .offset(y: -4)
            }
        }
    }

    private var bestStoryboard: Storyboard? {
        let covering = storyboards.filter { sb in
            if let last = sb.framePosition(at: time) {
                return last.sheet < sb.storyboardCount
            }
            return false
        }
        return covering.min { $0.interval < $1.interval } ?? storyboards.min { $0.interval < $1.interval }
    }

    private func frameImage(_ img: Image, from sb: Storyboard, pos: (sheet: Int, row: Int, col: Int)) -> some View {
        let scale = 160.0 / Double(sb.width)
        return img
            .resizable()
            .frame(
                width: Double(sb.storyboardWidth) * scale,
                height: Double(sb.storyboardHeight) * scale
            )
            .offset(x: -Double(pos.col) * 160, y: -Double(pos.row) * 90)
            .frame(width: 160, height: 90)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(.black.opacity(0.5))
            .frame(width: 160, height: 90)
            .overlay {
                Text(formatTimestamp(time))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white)
            }
    }

    private func formatTimestamp(_ seconds: Double) -> String {
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
