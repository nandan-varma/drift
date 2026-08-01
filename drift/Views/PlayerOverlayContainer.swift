import SwiftUI

struct PlayerOverlayContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

struct OverlayRegion<Content: View>: View {
    let alignment: Alignment
    let content: Content

    init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .allowsHitTesting(true)
    }
}

enum PlayerCoordinateSpace: String, CaseIterable {
    case playerFrame = "PlayerFrame"
    case scrubberBar = "ScrubberBar"
    case controlBar = "ControlBar"
}
