import SwiftUI
import AVKit

struct StatsOverlayView: View {
    let player: AVPlayer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            VStack(alignment: .leading, spacing: 4) {
                Text("Stats")
                    .font(.caption.weight(.semibold))
                Group {
                    Text("Rate: \(String(format: "%.2f", player.rate))x")
                    Text("Time: \(formatTime(player.currentTime().seconds))")
                    Text("Status: \(statusLabel)")
                }
                .font(.caption2.monospacedDigit())
            }
            .padding(8)
            .background(.ultraThinMaterial)
            .cornerRadius(8)
        }
    }

    private var statusLabel: String {
        switch player.timeControlStatus {
        case .paused: return "Paused"
        case .playing: return "Playing"
        case .waitingToPlayAtSpecifiedRate: return "Buffering"
        @unknown default: return "Unknown"
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard !seconds.isNaN, !seconds.isInfinite else { return "--:--" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
