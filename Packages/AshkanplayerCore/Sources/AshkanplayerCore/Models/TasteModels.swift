import Foundation

public struct TasteEvent: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case play
        case complete
        case skip
        case like
        case unlike
        case searchSelect
    }

    public let id: String
    public let trackID: String
    public let title: String
    public let artist: String
    public let genre: String?
    public let kind: Kind
    public let durationListened: TimeInterval
    public let timestamp: Date
    public let excludedFromTasteProfile: Bool

    public init(
        id: String = UUID().uuidString,
        trackID: String,
        title: String,
        artist: String,
        genre: String? = nil,
        kind: Kind,
        durationListened: TimeInterval = 0,
        timestamp: Date = Date(),
        excludedFromTasteProfile: Bool = false
    ) {
        self.id = id
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.genre = genre
        self.kind = kind
        self.durationListened = durationListened
        self.timestamp = timestamp
        self.excludedFromTasteProfile = excludedFromTasteProfile
    }
}

public struct RankedStatItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let subtitle: String?
    public let playCount: Int
    public let totalMinutes: Double

    public init(name: String, subtitle: String? = nil, playCount: Int, totalMinutes: Double) {
        self.name = name
        self.subtitle = subtitle
        self.playCount = playCount
        self.totalMinutes = totalMinutes
    }
}

public struct ListeningStatsSummary: Codable, Sendable {
    public let totalMinutes: Double
    public let totalPlays: Int
    public let uniqueArtistsCount: Int
    public let uniqueTracksCount: Int
    public let topArtists: [RankedStatItem]
    public let topTracks: [RankedStatItem]
    public let topGenres: [RankedStatItem]
    public let peakListeningHour: Int?

    public init(
        totalMinutes: Double,
        totalPlays: Int,
        uniqueArtistsCount: Int,
        uniqueTracksCount: Int,
        topArtists: [RankedStatItem],
        topTracks: [RankedStatItem],
        topGenres: [RankedStatItem],
        peakListeningHour: Int?
    ) {
        self.totalMinutes = totalMinutes
        self.totalPlays = totalPlays
        self.uniqueArtistsCount = uniqueArtistsCount
        self.uniqueTracksCount = uniqueTracksCount
        self.topArtists = topArtists
        self.topTracks = topTracks
        self.topGenres = topGenres
        self.peakListeningHour = peakListeningHour
    }
}

public struct UserPlaybackSettings: Codable, Sendable {
    public var wifiQuality: MediaQualityTier
    public var cellularQuality: MediaQualityTier
    public var downloadQuality: MediaQualityTier
    public var crossfadeSeconds: Double
    public var autoMixEnabled: Bool
    public var gaplessEnabled: Bool
    public var normalizeVolume: Bool
    public var autoplayEnabled: Bool
    public var smartShuffleEnabled: Bool
    public var fewerRepeatsEnabled: Bool
    public var equalizerBandsDB: [Double]
    public var equalizerPresetName: String
    public var maxCacheBytes: Int64
    public var preferredLyricLanguage: String
    public var pipedInstances: [String]
    public var customResolverEndpoint: String

    public static let defaultPipedInstances: [String] = [
        "https://pipedapi.kavin.rocks",
        "https://pipedapi.adminforge.de",
        "https://api.piped.yt",
        "https://inv.nadeko.net"
    ]

    public static let `default` = UserPlaybackSettings(
        wifiQuality: .veryHigh,
        cellularQuality: .high,
        downloadQuality: .lossless,
        crossfadeSeconds: 4.0,
        autoMixEnabled: false,
        gaplessEnabled: true,
        normalizeVolume: true,
        autoplayEnabled: true,
        smartShuffleEnabled: false,
        fewerRepeatsEnabled: true,
        equalizerBandsDB: Array(repeating: 0.0, count: 10),
        equalizerPresetName: "Flat",
        maxCacheBytes: 1_073_741_824, // 1 GB
        preferredLyricLanguage: "fa",
        pipedInstances: defaultPipedInstances,
        customResolverEndpoint: ""
    )

    public init(
        wifiQuality: MediaQualityTier,
        cellularQuality: MediaQualityTier,
        downloadQuality: MediaQualityTier,
        crossfadeSeconds: Double,
        autoMixEnabled: Bool,
        gaplessEnabled: Bool,
        normalizeVolume: Bool,
        autoplayEnabled: Bool,
        smartShuffleEnabled: Bool,
        fewerRepeatsEnabled: Bool,
        equalizerBandsDB: [Double],
        equalizerPresetName: String,
        maxCacheBytes: Int64,
        preferredLyricLanguage: String,
        pipedInstances: [String],
        customResolverEndpoint: String
    ) {
        self.wifiQuality = wifiQuality
        self.cellularQuality = cellularQuality
        self.downloadQuality = downloadQuality
        self.crossfadeSeconds = crossfadeSeconds
        self.autoMixEnabled = autoMixEnabled
        self.gaplessEnabled = gaplessEnabled
        self.normalizeVolume = normalizeVolume
        self.autoplayEnabled = autoplayEnabled
        self.smartShuffleEnabled = smartShuffleEnabled
        self.fewerRepeatsEnabled = fewerRepeatsEnabled
        self.equalizerBandsDB = equalizerBandsDB
        self.equalizerPresetName = equalizerPresetName
        self.maxCacheBytes = maxCacheBytes
        self.preferredLyricLanguage = preferredLyricLanguage
        self.pipedInstances = pipedInstances
        self.customResolverEndpoint = customResolverEndpoint
    }
}
