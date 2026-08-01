import AppKit
import AVFoundation
import MediaPlayer

enum MediaCenter {
    static func updateNowPlaying(video: VideoDetail, player: AVPlayer) {
        var info = [String: Any]()

        info[MPMediaItemPropertyTitle] = video.title
        info[MPMediaItemPropertyArtist] = video.author
        info[MPMediaItemPropertyAlbumTitle] = "YouTube"
        info[MPMediaItemPropertyMediaType] = MPMediaType.anyVideo.rawValue
        info[MPNowPlayingInfoPropertyIsLiveStream] = video.liveNow
        info[MPMediaItemPropertyPlaybackDuration] = video.lengthSeconds
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = player.currentTime().seconds
        info[MPNowPlayingInfoPropertyPlaybackRate] = player.rate

        if let url = video.bestThumbnailURL {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: url),
                   let image = NSImage(data: data) {
                    info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(
                        boundsSize: image.size
                    ) { _ in image }
                    await MainActor.run {
                        let current = MPNowPlayingInfoCenter.default().nowPlayingInfo
                        if current?[MPMediaItemPropertyTitle] as? String == video.title {
                            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
                        }
                    }
                }
            }
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    static func setupRemoteCommands(controller: PlayerController) {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak controller] _ in
            guard let ctrl = controller else { return .commandFailed }
            ctrl.player?.play()
            ctrl.player?.rate = ctrl.playbackRate
            return .success
        }
        center.pauseCommand.addTarget { [weak controller] _ in
            controller?.player?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak controller] _ in
            guard let ctrl = controller else { return .commandFailed }
            if ctrl.player?.timeControlStatus == .paused {
                ctrl.player?.rate = ctrl.playbackRate
            } else {
                ctrl.player?.pause()
            }
            return .success
        }

        center.skipBackwardCommand.addTarget { [weak controller] _ in
            controller?.seek(by: -10)
            return .success
        }
        center.skipForwardCommand.addTarget { [weak controller] _ in
            controller?.seek(by: 10)
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.preferredIntervals = [10]

        center.changePlaybackPositionCommand.addTarget { [weak controller] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            controller?.player?.seek(to: CMTime(seconds: e.positionTime, preferredTimescale: 600))
            return .success
        }

        center.changePlaybackRateCommand.addTarget { [weak controller] event in
            guard let e = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            controller?.player?.rate = e.playbackRate
            controller?.playbackRate = e.playbackRate
            return .success
        }
    }

    static func clearRemoteCommands() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.removeTarget(nil)
        center.pauseCommand.removeTarget(nil)
        center.togglePlayPauseCommand.removeTarget(nil)
        center.skipBackwardCommand.removeTarget(nil)
        center.skipForwardCommand.removeTarget(nil)
        center.changePlaybackPositionCommand.removeTarget(nil)
        center.changePlaybackRateCommand.removeTarget(nil)
    }
}
