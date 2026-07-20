import SwiftUI

struct VideoChaptersView: View {
    let chapters: [Chapter]
    let currentChapter: Chapter?
    let duration: Double
    let onSeek: (Double) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chapters) { ch in
                    Button {
                        onSeek(ch.startTime)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(ch.id == currentChapter?.id ? Color.accentColor : .secondary)
                                .frame(width: 6, height: 6)
                            Text(ch.title)
                                .font(.caption)
                                .lineLimit(1)
                            Text(formatTimestamp(ch.startTime))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            ch.id == currentChapter?.id
                                ? Color.accentColor.opacity(0.12)
                                : Color.secondary.opacity(0.08)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func formatTimestamp(_ seconds: Double) -> String {
        let total = Int(seconds)
        let m = total / 60
        let s = total % 60
        return m > 0 ? "\(m):\(String(format: "%02d", s))" : "0:\(String(format: "%02d", s))"
    }
}
