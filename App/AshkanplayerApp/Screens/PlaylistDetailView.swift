import SwiftUI
import SwiftData
import AshkanplayerCore
import PluginEngine

struct PlaylistDetailView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Query private var likedRecords: [LikedTrackRecord]

    let title: String
    let subtitle: String
    let tracks: [Track]
    let playlistRecord: PlaylistRecord?

    @State private var smartShuffleActive: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerBanner

                actionBar

                if tracks.isEmpty {
                    ContentUnavailableView(
                        "No tracks yet",
                        systemImage: "music.note",
                        description: Text("Add tracks from Search or import from Spotify.")
                    )
                    .padding(.top, 24)
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(tracks) { track in
                            TrackRowView(
                                track: track,
                                isCurrent: coordinator.playback.currentTrack?.id == track.id,
                                isLiked: coordinator.isLiked(trackID: track.id, likedRecords: likedRecords),
                                showSourceBadge: true,
                                onTap: {
                                    coordinator.playback.playTrack(track, inQueue: tracks)
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(
            LinearGradient(
                colors: [SpotifyTheme.accentGreenDark.opacity(0.32), SpotifyTheme.bgPrimary],
                startPoint: .top,
                endPoint: .init(x: 0.5, y: 0.35)
            )
            .ignoresSafeArea()
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let record = playlistRecord {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle(isOn: Binding(
                            get: { record.excludedFromTasteProfile },
                            set: { newValue in
                                record.excludedFromTasteProfile = newValue
                                try? modelContext.save()
                            }
                        )) {
                            Label("Exclude from Taste Profile", systemImage: "eye.slash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }

    private var headerBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(SpotifyTheme.textSecondary)
        }
        .padding(.top, 12)
    }

    private var actionBar: some View {
        HStack(spacing: 14) {
            Button {
                guard let first = tracks.first else { return }
                coordinator.playback.playTrack(first, inQueue: tracks)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(SpotifyTheme.accentGreen, in: Capsule())
            }
            .disabled(tracks.isEmpty)

            Button {
                smartShuffleActive.toggle()
                Task { await startSmartShuffle() }
            } label: {
                Label("Smart Shuffle", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(smartShuffleActive ? SpotifyTheme.accentGreen : .white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(SpotifyTheme.bgHighlight, in: Capsule())
            }
            .disabled(tracks.isEmpty)

            Spacer()
        }
    }

    private func startSmartShuffle() async {
        guard let seed = tracks.first else { return }
        let recs = (try? await coordinator.recommendationCoordinator.fetchRadioContinuation(seed: seed)) ?? []
        let mixed = SmartShuffleEngine.buildQueue(
            tracks: tracks,
            recommendations: recs,
            smartShuffle: smartShuffleActive,
            fewerRepeats: coordinator.settings.fewerRepeatsEnabled,
            recentTrackIDs: []
        )
        if let first = mixed.first {
            coordinator.playback.playTrack(first, inQueue: mixed)
        }
    }
}
