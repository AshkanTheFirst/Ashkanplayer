import SwiftUI
import SwiftData
import AshkanplayerCore

struct SearchView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Query private var likedRecords: [LikedTrackRecord]

    @State private var query: String = ""
    @State private var selectedSource: AudioSourceKind? = nil
    @State private var results: SearchResults = SearchResults()
    @State private var isSearching: Bool = false
    @State private var selectedTrackForSheet: Track?

    private let browseCategories: [(name: String, query: String, color: Color)] = [
        ("Pop", "Top Pop Hits", .pink),
        ("Electronic", "Electronic Chill", .teal),
        ("Lo-Fi", "Lofi Beats", .indigo),
        ("Rock", "Classic Rock", .orange),
        ("Persian", "Persian Music", .green),
        ("Jazz", "Modern Jazz", .purple),
        ("FLAC Open", "Ambient", SpotifyTheme.accentGreenDark),
        ("Soundtracks", "Film Score", .blue)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sourceFilterChips

                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Browse all")
                        .font(.headline)
                        .foregroundStyle(.white)
                    categoryGrid
                } else if isSearching {
                    ProgressView("Searching sources…")
                        .tint(SpotifyTheme.accentGreen)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else if results.tracks.isEmpty {
                    ContentUnavailableView(
                        "No matches found",
                        systemImage: "magnifyingglass",
                        description: Text("Try another keyword or switch source filter chips.")
                    )
                } else {
                    LazyVStack(spacing: 4) {
                        ForEach(results.tracks) { track in
                            TrackRowView(
                                track: track,
                                isCurrent: coordinator.playback.currentTrack?.id == track.id,
                                isLiked: coordinator.isLiked(trackID: track.id, likedRecords: likedRecords),
                                showSourceBadge: true,
                                onTap: {
                                    coordinator.playback.playTrack(track, inQueue: results.tracks)
                                },
                                onMoreTap: {
                                    selectedTrackForSheet = track
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Search")
        .searchable(text: $query, prompt: "What do you want to listen to?")
        .onSubmit(of: .search) {
            Task { await executeSearch() }
        }
        .onChange(of: selectedSource) { _, _ in
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Task { await executeSearch() }
            }
        }
        .confirmationDialog(
            selectedTrackForSheet?.title ?? "Track Options",
            isPresented: Binding(
                get: { selectedTrackForSheet != nil },
                set: { if !$0 { selectedTrackForSheet = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let track = selectedTrackForSheet {
                Button("Add to Queue") {
                    coordinator.playback.enqueue(track)
                }
                Button("Play Next") {
                    coordinator.playback.enqueue(track, playNext: true)
                }
                Button(coordinator.isLiked(trackID: track.id, likedRecords: likedRecords) ? "Remove Like" : "Like Song") {
                    coordinator.toggleLike(track: track, context: modelContext)
                }
            }
        }
    }

    private var sourceFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "All", isSelected: selectedSource == nil) {
                    selectedSource = nil
                }
                ForEach([AudioSourceKind.youtubeMusic, .jamendo, .internetArchive, .soundCloud], id: \.self) { kind in
                    chip(title: kind.badgeLabel, isSelected: selectedSource == kind) {
                        selectedSource = kind
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? .black : .white)
                .background(isSelected ? SpotifyTheme.accentGreen : SpotifyTheme.bgHighlight, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var categoryGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(browseCategories, id: \.name) { category in
                Button {
                    query = category.query
                    Task { await executeSearch() }
                } label: {
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(category.color.gradient)
                            .frame(height: 92)
                        Text(category.name)
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .padding(12)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func executeSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        results = await coordinator.registry.searchAll(query: trimmed, filter: selectedSource)
    }
}
