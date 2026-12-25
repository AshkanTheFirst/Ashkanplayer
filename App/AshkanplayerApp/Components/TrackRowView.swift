import SwiftUI
import AshkanplayerCore

struct TrackRowView: View {
    let track: Track
    var isCurrent: Bool = false
    var isLiked: Bool = false
    var showSourceBadge: Bool = true
    let onTap: () -> Void
    var onMoreTap: (() -> Void)? = nil

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                AsyncImage(url: track.artworkURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ZStack {
                            SpotifyTheme.bgHighlight
                            Image(systemName: "music.note")
                                .foregroundStyle(SpotifyTheme.textMuted)
                        }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.subheadline.weight(isCurrent ? .semibold : .medium))
                        .foregroundStyle(isCurrent ? SpotifyTheme.accentGreen : SpotifyTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if showSourceBadge {
                            SourceQualityBadge(sourceKind: track.sourceKind)
                        }
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(SpotifyTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if isLiked {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(SpotifyTheme.accentGreen)
                }

                if let onMoreTap {
                    Button(action: onMoreTap) {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(SpotifyTheme.textSecondary)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
