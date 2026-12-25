import SwiftUI
import AshkanplayerCore

struct FloatingMiniPlayer: View {
    @Environment(AppCoordinator.self) private var coordinator
    let namespace: Namespace.ID
    let onExpand: () -> Void

    var body: some View {
        if let track = coordinator.playback.currentTrack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    AsyncImage(url: track.artworkURL) { phase in
                        switch phase {
                        case .success(let img): img.resizable().scaledToFill()
                        default:
                            ZStack {
                                SpotifyTheme.bgHighlight
                                Image(systemName: "music.note").foregroundStyle(SpotifyTheme.textMuted)
                            }
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .matchedGeometryEffect(id: "playerArtwork", in: namespace)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SpotifyTheme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(track.artist)
                                .font(.caption)
                                .foregroundStyle(SpotifyTheme.textSecondary)
                                .lineLimit(1)
                            if let stream = coordinator.playback.currentStream {
                                Text("· \(stream.honestQualityBadge)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(stream.isLossless ? SpotifyTheme.accentGreen : SpotifyTheme.textMuted)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        coordinator.playback.togglePlayPause()
                    } label: {
                        Image(systemName: coordinator.playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)

                    Button {
                        coordinator.playback.skipNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                GeometryReader { proxy in
                    let progress = coordinator.playback.duration > 0
                        ? min(1.0, max(0.0, coordinator.playback.currentTime / coordinator.playback.duration))
                        : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(Color.white).frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 2)
                .padding(.horizontal, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(coordinator.currentArtworkTint.opacity(0.88))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
            )
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .onTapGesture(perform: onExpand)
            .gesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        if value.translation.width < -50 {
                            coordinator.playback.skipNext()
                        } else if value.translation.width > 50 {
                            coordinator.playback.skipPrevious()
                        } else if value.translation.height < -40 {
                            onExpand()
                        }
                    }
            )
        }
    }
}
