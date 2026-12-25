import SwiftUI
import SwiftData
import AshkanplayerCore
import PluginEngine

struct HomeView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Query(sort: \PlaylistRecord.updatedAt, order: .reverse) private var playlists: [PlaylistRecord]
    @Query(sort: \LikedTrackRecord.likedAt, order: .reverse) private var likedRecords: [LikedTrackRecord]

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                headerRow

                quickAccessGrid

                if coordinator.isLoadingHome && coordinator.homeShelves.isEmpty {
                    ProgressView("Curating your mixes…")
                        .tint(SpotifyTheme.accentGreen)
                        .frame(maxWidth: .infinity, minHeight: 160)
                }

                ForEach(coordinator.homeShelves) { shelf in
                    shelfSection(shelf)
                }

                if coordinator.homeShelves.isEmpty && !coordinator.isLoadingHome {
                    ContentUnavailableView(
                        "Welcome to Ashkanplayer",
                        systemImage: "music.note.list",
                        description: Text("Search for songs or import your Spotify library to personalize your Home feed.")
                    )
                    .padding(.top, 24)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(
            LinearGradient(
                colors: [coordinator.currentArtworkTint.opacity(0.35), SpotifyTheme.bgPrimary],
                startPoint: .top,
                endPoint: .init(x: 0.5, y: 0.28)
            )
            .ignoresSafeArea()
        )
        .refreshable {
            await coordinator.refreshHomeShelves()
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var headerRow: some View {
        HStack {
            Text(greeting)
                .font(.title2.bold())
                .foregroundStyle(.white)
            Spacer()
            NavigationLink {
                PersonalStatsView()
            } label: {
                Image(systemName: "chart.bar.xaxis")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
            }
            NavigationLink {
                SettingsView()
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
            }
        }
        .padding(.top, 8)
    }

    private var quickAccessGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            NavigationLink {
                PlaylistDetailView(
                    title: "Liked Songs",
                    subtitle: "\(likedRecords.count) songs",
                    tracks: likedRecords.map { $0.toTrack() },
                    playlistRecord: nil
                )
            } label: {
                quickTile(title: "Liked Songs", icon: "heart.fill", tint: .indigo)
            }
            .buttonStyle(.plain)

            ForEach(playlists.prefix(5)) { playlist in
                NavigationLink {
                    PlaylistDetailView(
                        title: playlist.name,
                        subtitle: "\(playlist.entries.count) songs",
                        tracks: playlist.toPlaylist().tracks,
                        playlistRecord: playlist
                    )
                } label: {
                    quickTile(title: playlist.name, icon: "music.note.list", tint: SpotifyTheme.accentGreenDark)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func quickTile(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Rectangle().fill(tint.gradient)
                Image(systemName: icon)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)

            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)
            Spacer(minLength: 4)
        }
        .background(SpotifyTheme.bgHighlight, in: RoundedRectangle(cornerRadius: 6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func shelfSection(_ shelf: HomeShelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(shelf.title)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                if let subtitle = shelf.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(SpotifyTheme.textSecondary)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(shelf.tracks) { track in
                        Button {
                            coordinator.playback.playTrack(track, inQueue: shelf.tracks)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                AsyncImage(url: track.artworkURL) { phase in
                                    switch phase {
                                    case .success(let image): image.resizable().scaledToFill()
                                    default:
                                        ZStack {
                                            SpotifyTheme.bgHighlight
                                            Image(systemName: "music.note")
                                                .font(.title2)
                                                .foregroundStyle(SpotifyTheme.textMuted)
                                        }
                                    }
                                }
                                .frame(width: 148, height: 148)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                Text(track.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundStyle(SpotifyTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 148, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
