import SwiftUI
import SwiftData
import AshkanplayerCore

struct LibraryView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LikedTrackRecord.likedAt, order: .reverse) private var likedRecords: [LikedTrackRecord]
    @Query(sort: \PlaylistRecord.updatedAt, order: .reverse) private var playlists: [PlaylistRecord]
    @Query(sort: \DownloadedTrackRecord.downloadedAt, order: .reverse) private var downloads: [DownloadedTrackRecord]

    @State private var showNewPlaylistAlert: Bool = false
    @State private var newPlaylistName: String = ""

    var body: some View {
        List {
            Section {
                NavigationLink {
                    PlaylistDetailView(
                        title: "Liked Songs",
                        subtitle: "\(likedRecords.count) songs",
                        tracks: likedRecords.map { $0.toTrack() },
                        playlistRecord: nil
                    )
                } label: {
                    libraryRow(
                        title: "Liked Songs",
                        subtitle: "Playlist · \(likedRecords.count) songs",
                        icon: "heart.fill",
                        tint: .indigo
                    )
                }

                NavigationLink {
                    PlaylistDetailView(
                        title: "Offline Downloads",
                        subtitle: "\(downloads.count) downloaded tracks",
                        tracks: downloads.map { dl in
                            Track(
                                id: dl.trackID,
                                title: dl.title,
                                artist: dl.artist,
                                album: dl.album,
                                duration: dl.duration,
                                sourceKind: .localOffline,
                                sourceID: dl.localFilename,
                                isFLACAvailable: dl.isLossless,
                                localFileURL: coordinator.cacheManager.offlineFileURL(filename: dl.localFilename)
                            )
                        },
                        playlistRecord: nil
                    )
                } label: {
                    libraryRow(
                        title: "Offline Downloads",
                        subtitle: "\(downloads.count) songs stored locally",
                        icon: "arrow.down.circle.fill",
                        tint: SpotifyTheme.accentGreenDark
                    )
                }
            }
            .listRowBackground(SpotifyTheme.bgPrimary)

            Section("Playlists") {
                ForEach(playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(
                            title: playlist.name,
                            subtitle: playlist.excludedFromTasteProfile ? "Excluded from taste profile" : "\(playlist.entries.count) songs",
                            tracks: playlist.toPlaylist().tracks,
                            playlistRecord: playlist
                        )
                    } label: {
                        libraryRow(
                            title: playlist.name,
                            subtitle: "\(playlist.entries.count) songs",
                            icon: "music.note.list",
                            tint: SpotifyTheme.bgHighlight
                        )
                    }
                }
                .onDelete(perform: deletePlaylists)
            }
            .listRowBackground(SpotifyTheme.bgPrimary)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Your Library")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    coordinator.isImporterPresented = true
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                Button {
                    newPlaylistName = ""
                    showNewPlaylistAlert = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("New Playlist", isPresented: $showNewPlaylistAlert) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Create") {
                let name = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                modelContext.insert(PlaylistRecord(name: name))
                try? modelContext.save()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func libraryRow(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(tint.gradient)
                Image(systemName: icon)
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(SpotifyTheme.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func deletePlaylists(at offsets: IndexSet) {
        for idx in offsets {
            modelContext.delete(playlists[idx])
        }
        try? modelContext.save()
    }
}
