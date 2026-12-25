import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import AshkanplayerCore
import SpotifyImporter

struct ImporterView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let initialFileURL: URL?

    @State private var playlistURLText: String = ""
    @State private var targetPlaylistName: String = "Imported Spotify Playlist"
    @State private var showFileImporter: Bool = false
    @State private var showWebImporter: Bool = false
    @State private var isWorking: Bool = false
    @State private var progressCurrent: Int = 0
    @State private var progressTotal: Int = 0
    @State private var statusMessage: String?
    @State private var capWarning: Bool = false
    @State private var uncertainMatches: [TrackMatchResult] = []

    var body: some View {
        Form {
            Section("Option 1: Exportify CSV / Spotify JSON") {
                Button {
                    showWebImporter = true
                } label: {
                    Label("Open Exportify in App", systemImage: "globe")
                }

                Button {
                    showFileImporter = true
                } label: {
                    Label("Choose .csv or .json File", systemImage: "doc.badge.plus")
                }
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Option 2: Public Spotify Playlist URL") {
                TextField("https://open.spotify.com/playlist/...", text: $playlistURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Save as Playlist Name", text: $targetPlaylistName)

                Button {
                    Task { await importFromPublicURL() }
                } label: {
                    Label("Import Public Playlist", systemImage: "link")
                }
                .disabled(playlistURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isWorking)

                if capWarning {
                    Text("Public URLs are capped at 100 tracks by Spotify. Use Exportify CSV or official JSON export for larger playlists or Liked Songs.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            if isWorking {
                Section("Matching Tracks") {
                    ProgressView(value: Double(progressCurrent), total: max(1.0, Double(progressTotal))) {
                        Text("Matched \(progressCurrent) of \(progressTotal)")
                    }
                    .tint(SpotifyTheme.accentGreen)
                }
                .listRowBackground(SpotifyTheme.bgElevated)
            }

            if let statusMessage {
                Section("Result") {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(SpotifyTheme.accentGreen)
                }
                .listRowBackground(SpotifyTheme.bgElevated)
            }

            if !uncertainMatches.isEmpty {
                Section("Needs Review (\(uncertainMatches.count))") {
                    ForEach(uncertainMatches) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.entry.title).foregroundStyle(.white)
                            Text("Artist: \(item.entry.artist) · Best confidence: \(Int(item.confidence * 100))%")
                                .font(.caption)
                                .foregroundStyle(SpotifyTheme.textSecondary)
                        }
                    }
                }
                .listRowBackground(SpotifyTheme.bgElevated)
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Import from Spotify")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.commaSeparatedText, .json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await importFile(url) }
            }
        }
        .sheet(isPresented: $showWebImporter) {
            SpotifyWebImporterSheet { downloadedURL in
                Task { await importFile(downloadedURL) }
            }
        }
        .task {
            if let initialFileURL {
                await importFile(initialFileURL)
            }
        }
    }

    private func importFromPublicURL() async {
        isWorking = true
        capWarning = false
        statusMessage = nil
        defer { isWorking = false }

        do {
            let result = try await SpotifyExportParser.fetchPublicPlaylist(urlString: playlistURLText)
            capWarning = result.isTruncatedAt100Cap
            let name = targetPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? result.name : targetPlaylistName
            await matchAndSave(entries: result.entries, playlistName: name, sourceURL: playlistURLText)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func importFile(_ url: URL) async {
        isWorking = true
        statusMessage = nil
        defer { isWorking = false }

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == "csv" {
                guard let csv = String(data: data, encoding: .utf8) else {
                    throw SpotifyImportError.invalidCSV
                }
                let entries = try SpotifyExportParser.parseExportifyCSV(csv)
                let fallbackName = url.deletingPathExtension().lastPathComponent
                await matchAndSave(entries: entries, playlistName: fallbackName, sourceURL: nil)
            } else {
                if let libraryEntries = try? SpotifyExportParser.parseYourLibraryJSON(data), !libraryEntries.isEmpty {
                    let matched = await runMatcher(entries: libraryEntries)
                    for track in matched {
                        modelContext.insert(LikedTrackRecord(from: track))
                    }
                    try? modelContext.save()
                    statusMessage = "Imported \(matched.count) Liked Songs."
                } else {
                    let playlists = try SpotifyExportParser.parsePlaylistJSON(data)
                    var totalAdded = 0
                    for pl in playlists {
                        totalAdded += await matchAndSave(entries: pl.tracks, playlistName: pl.name, sourceURL: nil)
                    }
                    statusMessage = "Imported \(playlists.count) playlist(s), added \(totalAdded) new tracks."
                }
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    @discardableResult
    private func matchAndSave(entries: [ImportedSpotifyEntry], playlistName: String, sourceURL: String?) async -> Int {
        let matchedTracks = await runMatcher(entries: entries)
        let descriptor = FetchDescriptor<PlaylistRecord>(predicate: #Predicate { $0.name == playlistName })
        let existingRecord = (try? modelContext.fetch(descriptor).first)

        let existingTracks = existingRecord?.toPlaylist().tracks ?? []
        let merge = PlaylistMergeService.merge(existing: existingTracks, incoming: matchedTracks)

        let record = existingRecord ?? PlaylistRecord(name: playlistName, spotifySourceURL: sourceURL)
        if existingRecord == nil {
            modelContext.insert(record)
        }
        // Clear and persist merged order non-destructively.
        for oldEntry in record.entries { modelContext.delete(oldEntry) }
        record.entries = merge.mergedTracks.enumerated().map { idx, track in
            PlaylistTrackEntry(orderIndex: idx, track: track, playlist: record)
        }
        record.updatedAt = Date()
        try? modelContext.save()

        statusMessage = "Saved \"\(playlistName)\": added \(merge.addedCount), skipped \(merge.skippedDuplicateCount) duplicates."
        return merge.addedCount
    }

    private func runMatcher(entries: [ImportedSpotifyEntry]) async -> [Track] {
        progressCurrent = 0
        progressTotal = entries.count
        let matchResults = await TrackMatcher.matchBatch(entries: entries, using: coordinator.registry) { done, total in
            Task { @MainActor in
                progressCurrent = done
                progressTotal = total
            }
        }
        uncertainMatches = matchResults.filter { !$0.isHighConfidence }
        return matchResults.compactMap(\.bestMatch)
    }
}
