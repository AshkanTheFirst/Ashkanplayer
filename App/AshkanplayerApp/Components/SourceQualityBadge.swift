import SwiftUI
import AshkanplayerCore

struct SourceQualityBadge: View {
    let sourceKind: AudioSourceKind
    var stream: StreamDescriptor? = nil
    var compact: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            if let stream, stream.isLossless {
                Image(systemName: "waveform")
                    .font(.system(size: compact ? 8 : 10, weight: .bold))
            }
            Text(labelText)
                .font(.system(size: compact ? 9 : 11, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2 : 4)
        .foregroundStyle(foregroundColor)
        .background(backgroundColor, in: Capsule())
    }

    private var labelText: String {
        if let stream {
            return stream.honestQualityBadge
        }
        return sourceKind.badgeLabel
    }

    private var isLosslessStyle: Bool {
        stream?.isLossless ?? sourceKind.supportsLossless
    }

    private var foregroundColor: Color {
        isLosslessStyle ? SpotifyTheme.accentGreen : SpotifyTheme.textSecondary
    }

    private var backgroundColor: Color {
        isLosslessStyle ? SpotifyTheme.accentGreen.opacity(0.16) : Color.white.opacity(0.08)
    }
}
