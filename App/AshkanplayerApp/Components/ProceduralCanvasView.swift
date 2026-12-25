import SwiftUI

/// Lightweight procedural Canvas-style player background reacting smoothly to playback state.
struct ProceduralCanvasView: View {
    let artworkURL: URL?
    let tintColor: Color
    let isPlaying: Bool

    @State private var phase: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                LinearGradient(
                    colors: [
                        tintColor.opacity(0.95),
                        SpotifyTheme.bgPrimary.opacity(0.92),
                        SpotifyTheme.bgPrimary
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Soft breathing aura orbs evoking Spotify Canvas motion without video bandwidth.
                Circle()
                    .fill(tintColor.opacity(0.45))
                    .frame(width: 320, height: 320)
                    .blur(radius: 90)
                    .offset(
                        x: CGFloat(sin(t * 0.45) * 60),
                        y: CGFloat(cos(t * 0.35) * 50) - 140
                    )

                Circle()
                    .fill(SpotifyTheme.accentGreen.opacity(isPlaying ? 0.14 : 0.05))
                    .frame(width: 240, height: 240)
                    .blur(radius: 80)
                    .offset(
                        x: CGFloat(cos(t * 0.4) * 70),
                        y: CGFloat(sin(t * 0.3) * 60) + 120
                    )
            }
            .ignoresSafeArea()
        }
    }
}
