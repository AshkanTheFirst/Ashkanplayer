import SwiftUI
import UIKit

enum SpotifyTheme {
    static let bgPrimary = Color(hex: 0x121212)
    static let bgElevated = Color(hex: 0x181818)
    static let bgHighlight = Color(hex: 0x282828)
    static let bgCard = Color(hex: 0x222222)
    static let accentGreen = Color(hex: 0x1ED760)
    static let accentGreenDark = Color(hex: 0x1DB954)
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: 0xB3B3B3)
    static let textMuted = Color(hex: 0x7A7A7A)
    static let danger = Color(hex: 0xE91429)
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

enum DominantColorExtractor {
    static func extractColor(from url: URL?) async -> Color {
        guard let url else { return Color(hex: 0x2A3B4C) }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let uiImage = UIImage(data: data),
              let cgImage = uiImage.cgImage else {
            return Color(hex: 0x2A3B4C)
        }
        let ciImage = CIImage(cgImage: cgImage)
        let extent = ciImage.extent
        let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: ciImage,
            kCIInputExtentKey: CIVector(cgRect: extent)
        ])
        guard let output = filter?.outputImage else { return Color(hex: 0x2A3B4C) }
        var bitmap = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        let r = Double(bitmap[0]) / 255.0
        let g = Double(bitmap[1]) / 255.0
        let b = Double(bitmap[2]) / 255.0
        // Slightly dampen luminance so white typography always remains high contrast.
        return Color(red: min(0.75, r * 0.85), green: min(0.75, g * 0.85), blue: min(0.75, b * 0.85))
    }
}
