import SwiftUI

struct VideoChaptersView: View {
    let chapters: [Chapter]
    let currentChapter: Chapter?
    let onSeek: (Double) -> Void
    var axis: Axis = .horizontal

    var body: some View {
        switch axis {
        case .horizontal: horizontalList
        case .vertical: verticalList
        }
    }

    private var horizontalList: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chapters) { ch in
                        chip(ch).id(ch.id)
                    }
                }
                .padding(.vertical, 2)
            }
            .mask(alignment: .leading) {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.95),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
            }
            .onChange(of: currentChapter?.id) {
                guard let id = currentChapter?.id else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    private func chip(_ ch: Chapter) -> some View {
        let isCurrent = ch.id == currentChapter?.id
        return Button {
            onSeek(ch.startTime)
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(isCurrent ? Color.accentColor : .secondary)
                    .frame(width: 6, height: 6)
                Text(ch.title).font(.caption).lineLimit(1)
                Text(formatTimestamp(ch.startTime)).font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isCurrent ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var verticalList: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(chapters) { ch in
                        row(ch).id(ch.id)
                    }
                }
            }
            .onChange(of: currentChapter?.id) {
                guard let id = currentChapter?.id else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    private func row(_ ch: Chapter) -> some View {
        let isCurrent = ch.id == currentChapter?.id
        return Button {
            onSeek(ch.startTime)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isCurrent ? "play.fill" : "circle.fill")
                    .font(isCurrent ? .system(size: 9) : .system(size: 5))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    .frame(width: 10)
                Text(ch.title)
                    .font(.callout)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(isCurrent ? .primary : .secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(formatTimestamp(ch.startTime))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isCurrent ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func formatTimestamp(_ seconds: Double) -> String {
        let total = Int(seconds)
        let m = total / 60
        let s = total % 60
        return m > 0 ? "\(m):\(String(format: "%02d", s))" : "0:\(String(format: "%02d", s))"
    }
}
