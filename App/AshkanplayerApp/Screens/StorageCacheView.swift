import SwiftUI
import SwiftData
import AshkanplayerCore

struct StorageCacheView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext

    @State private var breakdown = CacheBreakdown(
        audioStreamBytes: 0,
        artworkBytes: 0,
        lyricsBytes: 0,
        offlineDownloadsBytes: 0
    )
    @State private var showClearDownloadsConfirm: Bool = false
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section("Storage Breakdown") {
                sizeRow("Audio Stream Cache", bytes: breakdown.audioStreamBytes)
                sizeRow("Artwork Cache", bytes: breakdown.artworkBytes)
                sizeRow("Lyrics Cache", bytes: breakdown.lyricsBytes)
                sizeRow("Offline Downloads", bytes: breakdown.offlineDownloadsBytes, highlight: true)
            }

            Section("Temporary Cache Limit") {
                let mb = Binding<Double>(
                    get: { Double(coordinator.settings.maxCacheBytes) / 1_048_576.0 },
                    set: { coordinator.settings.maxCacheBytes = Int64($0 * 1_048_576.0) }
                )
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Max Cache Size")
                        Spacer()
                        Text("\(Int(mb.wrappedValue)) MB")
                            .foregroundStyle(SpotifyTheme.textSecondary)
                    }
                    Slider(value: mb, in: 128...4096, step: 128)
                        .tint(SpotifyTheme.accentGreen)
                }
            }

            Section("Actions") {
                Button {
                    Task { await clearTemporaryCaches() }
                } label: {
                    Label("Clear Cache (Keep Downloads)", systemImage: "trash")
                        .foregroundStyle(.white)
                }

                Button(role: .destructive) {
                    showClearDownloadsConfirm = true
                } label: {
                    Label("Delete All Offline Downloads", systemImage: "trash.fill")
                }
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(SpotifyTheme.accentGreen)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Storage & Cache")
        .task { await reloadBreakdown() }
        .confirmationDialog(
            "Delete all offline downloaded songs?",
            isPresented: $showClearDownloadsConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete All Downloads", role: .destructive) {
                Task { await deleteDownloads() }
            }
        } message: {
            Text("This removes downloaded files from Documents/OfflineAudio. Temporary caches are unaffected.")
        }
    }

    private func sizeRow(_ title: String, bytes: Int64, highlight: Bool = false) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            Text(CacheBreakdown.formattedBytes(bytes))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(highlight ? SpotifyTheme.accentGreen : SpotifyTheme.textSecondary)
        }
        .listRowBackground(SpotifyTheme.bgElevated)
    }

    private func reloadBreakdown() async {
        breakdown = await coordinator.cacheManager.computeBreakdown()
    }

    private func protectedActiveURLs() -> Set<URL> {
        guard let url = coordinator.playback.currentStream?.url, url.isFileURL else { return [] }
        return [url]
    }

    private func clearTemporaryCaches() async {
        do {
            try await coordinator.cacheManager.clearTemporaryCaches(activeProtectedURLs: protectedActiveURLs())
            await reloadBreakdown()
            statusMessage = "Temporary caches cleared. Offline Downloads preserved."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func deleteDownloads() async {
        do {
            try await coordinator.cacheManager.deleteAllOfflineDownloads(activeProtectedURLs: protectedActiveURLs())
            let records = (try? modelContext.fetch(FetchDescriptor<DownloadedTrackRecord>())) ?? []
            for record in records { modelContext.delete(record) }
            try? modelContext.save()
            await reloadBreakdown()
            statusMessage = "Offline downloads deleted."
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
