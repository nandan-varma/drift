import AVKit
import SwiftUI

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

            guard event.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return event }
            return Self.handleKey(event.keyCode, modifiers: event.modifierFlags, controller: c) ? nil : event
        }

        private static let keyActions: [(code: UInt16, needsShift: Bool, run: (PlayerController) -> Void)] = [
            (49, false, { $0.togglePlayPause() }),
            (123, true, { $0.stepFrame(by: -1) }),
            (124, true, { $0.stepFrame(by: 1) }),
            (123, false, { $0.seek(by: -5) }),
            (124, false, { $0.seek(by: 5) }),
            (38, false, { $0.seek(by: -10) }),
            (40, false, { $0.togglePlayPause() }),
            (37, false, { $0.seek(by: 10) }),
            (46, false, { $0.toggleMute() }),
            (3, false, { $0.enterFullScreen() }),
        ]

        static func handleKey(_ keyCode: UInt16, modifiers: NSEvent.ModifierFlags, controller: PlayerController) -> Bool {
            let shift = modifiers.contains(.shift)
            guard let action = keyActions.first(where: { $0.code == keyCode && $0.needsShift == shift }) else { return false }
            action.run(controller)
            return true
        }

        func updateOverlay(view: AVPlayerView, content: AnyView?) {
            if let content {
                if let hv = hostingView {
                    hv.rootView = content
                    hv.frame = view.bounds
                } else {
                    let hv = NSHostingView(rootView: content)
                    hv.translatesAutoresizingMaskIntoConstraints = true
                    hv.autoresizingMask = [.width, .height]
                    hv.frame = view.bounds
                    view.addSubview(hv)
                    hostingView = hv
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
