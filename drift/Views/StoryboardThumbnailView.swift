import SwiftUI

struct StoryboardThumbnailView: View {
    let storyboards: [Storyboard]
    let time: Double
    let videoDuration: Double

    var body: some View {
        if let sb = storyboards.first, videoDuration > 0 {
            let fraction = time / videoDuration
            let totalFrames = sb.count * sb.storyboardCount
            let frameIndex = min(Int(fraction * Double(totalFrames)), totalFrames - 1)
            let row = frameIndex / sb.storyboardCount
            let col = frameIndex % sb.storyboardCount

            AsyncImage(url: URL(string: sb.url)) { phase in
                if case .success(let img) = phase {
                    img
                        .resizable()
                        .scaledToFill()
                        .frame(width: 160, height: 90)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.black.opacity(0.5))
                        .frame(width: 160, height: 90)
                        .overlay {
                            Text(formatTimestamp(time))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.white)
                        }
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
