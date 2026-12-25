import SwiftUI
import AshkanplayerCore

struct QueueView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let baseOffset = max(0, coordinator.playback.currentIndex + 1)
        let upcoming = coordinator.playback.upcomingTracks

        List {
            if let current = coordinator.playback.currentTrack {
                Section("Now Playing") {
                    TrackRowView(track: current, isCurrent: true, onTap: {})
                        .listRowBackground(SpotifyTheme.bgPrimary)
                }
            }

            Section("Next in Queue") {
                ForEach(upcoming) { track in
                    TrackRowView(
                        track: track,
                        isCurrent: false,
                        onTap: {
                            coordinator.playback.playTrack(track, inQueue: coordinator.playback.queue)
                        }
                    )
                    .listRowBackground(SpotifyTheme.bgPrimary)
                }
                .onDelete { offsets in
                    let adjusted = IndexSet(offsets.map { $0 + baseOffset })
                    coordinator.playback.removeFromQueue(at: adjusted)
                }
                .onMove { source, destination in
                    let adjustedSource = IndexSet(source.map { $0 + baseOffset })
                    coordinator.playback.moveQueueItems(from: adjustedSource, to: destination + baseOffset)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Queue")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                EditButton()
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
