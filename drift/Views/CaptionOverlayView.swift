import SwiftUI

struct CaptionOverlayView: View {
    let cues: [VTTCue]
    let currentTime: Double

    private var activeCue: VTTCue? {
        cues.first(where: { $0.start <= currentTime && $0.end > currentTime })
    }

    var body: some View {
        Group {
            if let cue = activeCue {
                Text(cue.text)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    .shadow(radius: 2)
                    .padding(.horizontal, 40)
                    .padding(.bottom, 8)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: activeCue?.id)
    }
}
