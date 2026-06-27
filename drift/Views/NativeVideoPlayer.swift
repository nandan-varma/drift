import SwiftUI
import AVKit

struct NativeVideoPlayer: NSViewRepresentable {
    let player: AVPlayer
    let controller: PlayerController
    let videoGravity: AVLayerVideoGravity
    let overlayContent: AnyView?

    init(player: AVPlayer, controller: PlayerController,
         videoGravity: AVLayerVideoGravity = .resizeAspect,
         overlayContent: (any View)? = nil) {
        self.player = player
        self.controller = controller
        self.videoGravity = videoGravity
        self.overlayContent = overlayContent.map { AnyView($0) }
    }

    class Coordinator: NSObject {
        var monitor: Any?
        weak var controller: PlayerController?
        var hostingView: NSHostingView<AnyView>?

        deinit {
            if let m = monitor { NSEvent.removeMonitor(m) }
        }

        func start() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                return self?.handle(event) ?? event
            }
        }

        func handle(_ event: NSEvent) -> NSEvent? {
            let r = NSApp.keyWindow?.firstResponder
            guard !(r is NSTextView || r is NSTextField) else { return event }
            guard let c = controller else { return event }

            guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }

            switch event.keyCode {
            case 49: c.togglePlayPause()
            case 124 where event.modifierFlags.contains(.shift): c.stepFrame(by: 1)
            case 123 where event.modifierFlags.contains(.shift): c.stepFrame(by: -1)
            case 123: c.seek(by: -5)
            case 124: c.seek(by: 5)
            case 38:  c.seek(by: -10)
            case 40:  c.togglePlayPause()
            case 37:  c.seek(by: 10)
            case 46:  c.toggleMute()
            case 3:   c.enterFullScreen()
            default: return event
            }
            return nil
        }

        func updateOverlay(view: AVPlayerView, content: AnyView?) {
            if let content {
                if hostingView == nil {
                    let hv = NSHostingView(rootView: content)
                    hv.translatesAutoresizingMaskIntoConstraints = false
                    view.addSubview(hv)
                    NSLayoutConstraint.activate([
                        hv.topAnchor.constraint(equalTo: view.topAnchor),
                        hv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                        hv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                        hv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                    ])
                    hostingView = hv
                } else {
                    hostingView?.rootView = content
                }
            } else {
                hostingView?.removeFromSuperview()
                hostingView = nil
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.allowsPictureInPicturePlayback = true
        let c = context.coordinator
        c.controller = controller
        c.start()
        c.updateOverlay(view: view, content: overlayContent)
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        context.coordinator.controller = controller
        view.videoGravity = videoGravity
        context.coordinator.updateOverlay(view: view, content: overlayContent)
    }
}
