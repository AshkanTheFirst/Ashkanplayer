import SwiftUI
import AshkanplayerCore

struct PersonalStatsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var summary: ListeningStatsSummary?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let summary {
                    HStack(spacing: 12) {
                        statTile("Minutes", value: String(format: "%.0f", summary.totalMinutes))
                        statTile("Plays", value: "\(summary.totalPlays)")
                        statTile("Artists", value: "\(summary.uniqueArtistsCount)")
                    }

                    if !summary.topArtists.isEmpty {
                        rankedSection("Top Artists", items: summary.topArtists)
                    }

                    if !summary.topTracks.isEmpty {
                        rankedSection("Top Tracks", items: summary.topTracks)
                    }
                } else {
                    ContentUnavailableView(
                        "No Stats Yet",
                        systemImage: "chart.bar",
                        description: Text("Listen to a few tracks to build your personal on-device Wrapped.")
                    )
                }
            }
            .padding(16)
        }
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Listening Stats")
        .task {
            summary = coordinator.tasteEngine.computePersonalWrapped()
        }
    }

    private func statTile(_ label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.bold())
                .foregroundStyle(SpotifyTheme.accentGreen)
            Text(label)
                .font(.caption)
                .foregroundStyle(SpotifyTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(SpotifyTheme.bgElevated, in: RoundedRectangle(cornerRadius: 12))
    }

    private func rankedSection(_ title: String, items: [RankedStatItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                HStack(spacing: 12) {
                    Text("\(idx + 1)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(SpotifyTheme.accentGreen)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).foregroundStyle(.white).font(.subheadline.weight(.semibold))
                        if let subtitle = item.subtitle {
                            Text(subtitle).foregroundStyle(SpotifyTheme.textSecondary).font(.caption)
                        }
                    }
                    Spacer()
                    Text("\(item.playCount) plays")
                        .font(.caption)
                        .foregroundStyle(SpotifyTheme.textSecondary)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(14)
        .background(SpotifyTheme.bgElevated, in: RoundedRectangle(cornerRadius: 12))
    }
}
