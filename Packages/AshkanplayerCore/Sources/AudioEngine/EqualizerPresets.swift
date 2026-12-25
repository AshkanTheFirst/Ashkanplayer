import Foundation

public struct EqualizerPreset: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let bandsDB: [Double]

    public init(name: String, bandsDB: [Double]) {
        self.name = name
        self.bandsDB = bandsDB
    }
}

public enum EqualizerPresets {
    public static let frequenciesHz: [Double] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    public static let all: [EqualizerPreset] = [
        EqualizerPreset(name: "Flat", bandsDB: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        EqualizerPreset(name: "Bass Boost", bandsDB: [6, 5, 4, 2, 0, 0, 0, 0, 1, 1]),
        EqualizerPreset(name: "Electronic", bandsDB: [4, 3.5, 1.5, 0, -1, 1, 2, 3, 4, 4.5]),
        EqualizerPreset(name: "Acoustic", bandsDB: [3, 2.5, 1, 0.5, 1.5, 2, 2.5, 2, 1.5, 1]),
        EqualizerPreset(name: "Vocal", bandsDB: [-2, -1.5, -0.5, 1.5, 3.5, 4, 3, 1.5, 0, -1]),
        EqualizerPreset(name: "Rock", bandsDB: [4.5, 3.5, 1.5, -1, -1.5, 0.5, 2.5, 3.5, 4, 4]),
        EqualizerPreset(name: "Late Night", bandsDB: [3, 2, 1, 0, -0.5, -0.5, -1, -1.5, -2, -2.5])
    ]

    public static func preset(named name: String) -> EqualizerPreset {
        all.first(where: { $0.name == name }) ?? all[0]
    }

    /// Builds an FFmpeg `af` filter chain compatible with `libmpv`'s `af` property.
    public static func ffmpegFilterString(bands: [Double], normalize: Bool, autoMixHighPass: Bool = false) -> String {
        var filters: [String] = []

        for (index, freq) in frequenciesHz.enumerated() {
            let gain = index < bands.count ? max(-12.0, min(12.0, bands[index])) : 0.0
            if abs(gain) >= 0.1 {
                let formattedFreq = Int(freq)
                let formattedGain = String(format: "%.1f", gain)
                filters.append("equalizer=f=\(formattedFreq):width_type=o:width=1.0:g=\(formattedGain)")
            }
        }

        if autoMixHighPass {
            filters.append("highpass=f=180")
        }

        if normalize {
            filters.append("loudnorm=I=-14:TP=-1.0:LRA=11")
        }

        return filters.joined(separator: ",")
    }
}
