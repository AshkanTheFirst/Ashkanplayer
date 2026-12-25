import SwiftUI
import SwiftData
import AVKit
import AshkanplayerCore

struct FullPlayerView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Query private var likedRecords: [LikedTrackRecord]

    let namespace: Namespace.ID

    @State private var isDraggingScrubber: Bool = false
    @State private var scrubValue: Double = 0
    @State private var showSleepSheet: Bool = false
    @State private var showEqualizerSheet: Bool = false
    @State private var showQueueSheet: Bool = false
    @State private var showLyricsSheet: Bool = false

    var body: some View {
        ZStack {
            ProceduralCanvasView(
                artworkURL: coordinator.playback.currentTrack?.artworkURL,
                tintColor: coordinator.currentArtworkTint,
                isPlaying: coordinator.playback.isPlaying
            )

            VStack(spacing: 18) {
                topBar

                Spacer(minLength: 8)

                artworkView

                trackInfoRow

                scrubberSection

                transportControls

                bottomUtilityRow
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .sheet(isPresented: $showLyricsSheet) {
            if let track = coordinator.playback.currentTrack {
                LyricsView(track: track)
                    .environment(coordinator)
            }
        }
        .sheet(isPresented: $showQueueSheet) {
            NavigationStack {
                QueueView()
            }
            .environment(coordinator)
        }
        .sheet(isPresented: $showEqualizerSheet) {
            NavigationStack {
                EqualizerView()
            }
            .environment(coordinator)
        }
        .confirmationDialog("Sleep Timer", isPresented: $showSleepSheet, titleVisibility: .visible) {
            Button("15 minutes") { coordinator.playback.setSleepTimer(minutes: 15) }
            Button("30 minutes") { coordinator.playback.setSleepTimer(minutes: 30) }
            Button("45 minutes") { coordinator.playback.setSleepTimer(minutes: 45) }
            Button("60 minutes") { coordinator.playback.setSleepTimer(minutes: 60) }
            Button("Turn Off", role: .destructive) { coordinator.playback.setSleepTimer(minutes: nil) }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
                    coordinator.isFullPlayerPresented = false
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
            }

            Spacer()

            VStack(spacing: 2) {
                Text("PLAYING NOW")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(SpotifyTheme.textSecondary)
                if let stream = coordinator.playback.currentStream {
                    SourceQualityBadge(sourceKind: stream.sourceKind, stream: stream, compact: true)
                }
            }

            Spacer()

            Button {
                showEqualizerSheet = true
            } label: {
                Image(systemName: "slider.vertical.3")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
            }
        }
        .padding(.top, 8)
    }

    private var artworkView: some View {
        let track = coordinator.playback.currentTrack
        return AsyncImage(url: track?.artworkURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    SpotifyTheme.bgHighlight
                    Image(systemName: "music.note")
                        .font(.system(size: 64))
                        .foregroundStyle(SpotifyTheme.textMuted)
                }
            }
        }
        .frame(maxWidth: 340, maxHeight: 340)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
        .scaleEffect(coordinator.playback.isPlaying ? 1.0 : 0.94)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: coordinator.playback.isPlaying)
        .matchedGeometryEffect(id: "playerArtwork", in: namespace)
    }

    private var trackInfoRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(coordinator.playback.currentTrack?.title ?? "Not Playing")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(coordinator.playback.currentTrack?.artist ?? "")
                    .font(.subheadline)
                    .foregroundStyle(SpotifyTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if let track = coordinator.playback.currentTrack {
                let liked = coordinator.isLiked(trackID: track.id, likedRecords: likedRecords)
                Button {
                    coordinator.toggleLike(track: track, context: modelContext)
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.title2)
                        .foregroundStyle(liked ? SpotifyTheme.accentGreen : .white)
                        .frame(width: 44, height: 44)
                }
            }
        }
        .padding(.top, 8)
    }

    private var scrubberSection: some View {
        let duration = max(1, coordinator.playback.duration)
        let current = isDraggingScrubber ? scrubValue : coordinator.playback.currentTime
        return VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { min(duration, max(0, current)) },
                    set: { scrubValue = $0 }
                ),
                in: 0...duration,
                onEditingChanged: { editing in
                    isDraggingScrubber = editing
                    if !editing {
                        coordinator.playback.seek(to: scrubValue)
                    }
                }
            )
            .tint(.white)

            HStack {
                Text(formatTime(current))
                Spacer()
                Text(formatTime(coordinator.playback.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(SpotifyTheme.textSecondary)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 0) {
            Button {
                coordinator.playback.isShuffleEnabled.toggle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.title3)
                    .foregroundStyle(coordinator.playback.isShuffleEnabled ? SpotifyTheme.accentGreen : .white)
            }
            Spacer()
            Button {
                coordinator.playback.skipPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title)
                    .foregroundStyle(.white)
            }
            Spacer()
            Button {
                coordinator.playback.togglePlayPause()
            } label: {
                ZStack {
                    Circle().fill(.white).frame(width: 68, height: 68)
                    if coordinator.playback.isBuffering {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: coordinator.playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title)
                            .foregroundStyle(.black)
                            .offset(x: coordinator.playback.isPlaying ? 0 : 2)
                    }
                }
            }
            Spacer()
            Button {
                coordinator.playback.skipNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title)
                    .foregroundStyle(.white)
            }
            Spacer()
            Button {
                switch coordinator.playback.repeatMode {
                case .off: coordinator.playback.repeatMode = .all
                case .all: coordinator.playback.repeatMode = .one
                case .one: coordinator.playback.repeatMode = .off
                }
            } label: {
                Image(systemName: coordinator.playback.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.title3)
                    .foregroundStyle(coordinator.playback.repeatMode == .off ? .white : SpotifyTheme.accentGreen)
            }
        }
        .padding(.vertical, 6)
    }

    private var bottomUtilityRow: some View {
        HStack {
            AirPlayRoutePicker()
                .frame(width: 36, height: 36)

            Spacer()

            Button {
                showLyricsSheet = true
            } label: {
                Label("Lyrics", systemImage: "quote.bubble")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }

            Spacer()

            Button {
                showSleepSheet = true
            } label: {
                Image(systemName: coordinator.playback.sleepTimerEndDate != nil ? "moon.zzz.fill" : "moon.zzz")
                    .foregroundStyle(coordinator.playback.sleepTimerEndDate != nil ? SpotifyTheme.accentGreen : .white)
                    .frame(width: 36, height: 36)
            }

            Button {
                showQueueSheet = true
            } label: {
                Image(systemName: "list.bullet")
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
            }
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.activeTintColor = UIColor(SpotifyTheme.accentGreen)
        picker.tintColor = .white
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
