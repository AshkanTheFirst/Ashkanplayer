import SwiftUI
import AshkanplayerCore

struct ArtistView: View {
    @Environment(AppCoordinator.self) private var coordinator
    let artist: Artist

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(artist.name)
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                    if let bio = artist.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.subheadline)
                            .foregroundStyle(SpotifyTheme.textSecondary)
                    }
                }
                if !artist.topTracks.isEmpty {
                    Text("Popular").font(.title3.bold()).foregroundStyle(.white)
                    ForEach(artist.topTracks) { track in
                        TrackRowView(track: track) {
                            coordinator.playback.playTrack(track, inQueue: artist.topTracks)
                        }
                    }
                }
                if !artist.albums.isEmpty {
                    Text("Albums").font(.title3.bold()).foregroundStyle(.white)
                    ForEach(artist.albums) { album in
                        NavigationLink {
                            AlbumView(album: album)
                        } label: {
                            HStack {
                                Text(album.title).foregroundStyle(.white)
                                Spacer()
                                if let year = album.releaseYear {
                                    Text(String(year)).foregroundStyle(SpotifyTheme.textSecondary)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
    }
}

struct AlbumView: View {
    @Environment(AppCoordinator.self) private var coordinator
    let album: Album

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(album.title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text(album.artist)
                    .font(.subheadline)
                    .foregroundStyle(SpotifyTheme.textSecondary)

                ForEach(album.tracks) { track in
                    TrackRowView(track: track) {
                        coordinator.playback.playTrack(track, inQueue: album.tracks)
                    }
                }
            }
            .padding(16)
        }
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
    }
}
