import SwiftUI
import AVKit

final class PlayerController {
    weak var player: AVPlayer?
    var videoId: String = ""
    var playbackRate: Float = 1.0

    func togglePlayPause() {
        guard let p = player else { return }
        p.timeControlStatus == .paused ? (p.rate = playbackRate) : p.pause()
    }

    func seek(by seconds: Double) {
        guard let p = player else { return }
        let t = max(0, p.currentTime().seconds + seconds)
        p.seek(to: CMTime(seconds: t, preferredTimescale: 600))
    }

    func toggleMute() { player?.isMuted.toggle() }

    func copyLink() {
        guard !videoId.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://youtu.be/\(videoId)", forType: .string)
    }

    func enterFullScreen() { NSApp.keyWindow?.toggleFullScreen(nil) }

    func stepFrame(by count: Int) {
        player?.currentItem?.step(byCount: count)
    }

    func captureFrame() {
        guard let item = player?.currentItem else { return }
        let time = item.currentTime()
        let gen = AVAssetImageGenerator(asset: item.asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        guard let cgImage = try? gen.copyCGImage(at: time, actualTime: nil) else { return }
        let img = NSImage(cgImage: cgImage, size: NSSize(
            width: cgImage.width,
            height: cgImage.height
        ))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([img])
    }
}

private struct PlayerControllerKey: FocusedValueKey {
    typealias Value = PlayerController
}

extension FocusedValues {
    var playerController: PlayerController? {
        get { self[PlayerControllerKey.self] }
        set { self[PlayerControllerKey.self] = newValue }
    }
}
