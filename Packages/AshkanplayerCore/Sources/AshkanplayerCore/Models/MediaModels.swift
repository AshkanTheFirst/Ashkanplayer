import Foundation

public enum AudioSourceKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case youtubeMusic = "youtube_music"
    case jamendo = "jamendo"
    case internetArchive = "internet_archive"
    case soundCloud = "soundcloud"
    case localOffline = "local_offline"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .youtubeMusic: return "YT Music"
        case .jamendo: return "Jamendo"
        case .internetArchive: return "Archive"
        case .soundCloud: return "SoundCloud"
        case .localOffline: return "Offline"
        case .custom: return "Custom"
        }
    }

    public var badgeLabel: String {
        switch self {
        case .youtubeMusic: return "YT Music"
        case .jamendo: return "Jamendo FLAC"
        case .internetArchive: return "Archive FLAC"
        case .soundCloud: return "SoundCloud"
        case .localOffline: return "Downloaded"
        case .custom: return "Custom"
        }
    }

    public var supportsLossless: Bool {
        switch self {
        case .jamendo, .internetArchive, .localOffline:
            return true
        case .youtubeMusic, .soundCloud, .custom:
            return false
        }
    }
}

public enum MediaQualityTier: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case normal
    case high
    case veryHigh
    case lossless

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .low: return "Low"
        case .normal: return "Normal"
        case .high: return "High"
        case .veryHigh: return "Very High"
        case .lossless: return "Lossless"
        }
    }

    public var subtitle: String {
        switch self {
        case .low: return "Up to 64 kbps · Lowest data use"
        case .normal: return "Up to 128 kbps · Standard quality"
        case .high: return "Up to 192 kbps · Balanced quality"
        case .veryHigh: return "Up to 320 kbps · Best lossy quality"
        case .lossless: return "FLAC when available · Honest fallback"
        }
    }

    public var maxBitrateKbps: Int? {
        switch self {
        case .low: return 64
        case .normal: return 128
        case .high: return 192
        case .veryHigh: return 320
        case .lossless: return nil
        }
    }
}

public struct Track: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var title: String
    public var artist: String
    public var artistID: String?
    public var album: String?
    public var albumID: String?
    public var duration: TimeInterval
    public var artworkURL: URL?
    public var sourceKind: AudioSourceKind
    public var sourceID: String
    public var isrc: String?
    public var spotifyURI: String?
    public var releaseYear: Int?
    public var explicit: Bool
    public var isFLACAvailable: Bool
    public var localFileURL: URL?
    public var trackNumber: Int?

    public init(
        id: String,
        title: String,
        artist: String,
        artistID: String? = nil,
        album: String? = nil,
        albumID: String? = nil,
        duration: TimeInterval = 0,
        artworkURL: URL? = nil,
        sourceKind: AudioSourceKind,
        sourceID: String,
        isrc: String? = nil,
        spotifyURI: String? = nil,
        releaseYear: Int? = nil,
        explicit: Bool = false,
        isFLACAvailable: Bool = false,
        localFileURL: URL? = nil,
        trackNumber: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artistID = artistID
        self.album = album
        self.albumID = albumID
        self.duration = duration
        self.artworkURL = artworkURL
        self.sourceKind = sourceKind
        self.sourceID = sourceID
        self.isrc = isrc
        self.spotifyURI = spotifyURI
        self.releaseYear = releaseYear
        self.explicit = explicit
        self.isFLACAvailable = isFLACAvailable
        self.localFileURL = localFileURL
        self.trackNumber = trackNumber
    }

    public var formattedDuration: String {
        guard duration.isFinite, duration > 0 else { return "--:--" }
        let totalSeconds = Int(duration.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

public struct Album: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var title: String
    public var artist: String
    public var artistID: String?
    public var artworkURL: URL?
    public var releaseYear: Int?
    public var sourceKind: AudioSourceKind
    public var sourceID: String
    public var tracks: [Track]

    public init(
        id: String,
        title: String,
        artist: String,
        artistID: String? = nil,
        artworkURL: URL? = nil,
        releaseYear: Int? = nil,
        sourceKind: AudioSourceKind,
        sourceID: String,
        tracks: [Track] = []
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artistID = artistID
        self.artworkURL = artworkURL
        self.releaseYear = releaseYear
        self.sourceKind = sourceKind
        self.sourceID = sourceID
        self.tracks = tracks
    }
}

public struct Artist: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var imageURL: URL?
    public var bio: String?
    public var sourceKind: AudioSourceKind
    public var sourceID: String
    public var topTracks: [Track]
    public var albums: [Album]

    public init(
        id: String,
        name: String,
        imageURL: URL? = nil,
        bio: String? = nil,
        sourceKind: AudioSourceKind,
        sourceID: String,
        topTracks: [Track] = [],
        albums: [Album] = []
    ) {
        self.id = id
        self.name = name
        self.imageURL = imageURL
        self.bio = bio
        self.sourceKind = sourceKind
        self.sourceID = sourceID
        self.topTracks = topTracks
        self.albums = albums
    }
}

public struct Playlist: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var descriptionText: String
    public var coverURL: URL?
    public var tracks: [Track]
    public var createdAt: Date
    public var updatedAt: Date
    public var excludedFromTasteProfile: Bool
    public var spotifySourceURL: String?

    public init(
        id: String = UUID().uuidString,
        name: String,
        descriptionText: String = "",
        coverURL: URL? = nil,
        tracks: [Track] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        excludedFromTasteProfile: Bool = false,
        spotifySourceURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.descriptionText = descriptionText
        self.coverURL = coverURL
        self.tracks = tracks
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.excludedFromTasteProfile = excludedFromTasteProfile
        self.spotifySourceURL = spotifySourceURL
    }
}

public struct StreamDescriptor: Codable, Hashable, Sendable {
    public let url: URL
    public let codec: String
    public let bitrateKbps: Int?
    public let isLossless: Bool
    public let bitDepth: Int?
    public let sampleRateHz: Int?
    public let sourceKind: AudioSourceKind
    public let expiresAt: Date?
    public let mimeType: String?

    public init(
        url: URL,
        codec: String,
        bitrateKbps: Int? = nil,
        isLossless: Bool = false,
        bitDepth: Int? = nil,
        sampleRateHz: Int? = nil,
        sourceKind: AudioSourceKind,
        expiresAt: Date? = nil,
        mimeType: String? = nil
    ) {
        self.url = url
        self.codec = codec
        self.bitrateKbps = bitrateKbps
        self.isLossless = isLossless
        self.bitDepth = bitDepth
        self.sampleRateHz = sampleRateHz
        self.sourceKind = sourceKind
        self.expiresAt = expiresAt
        self.mimeType = mimeType
    }

    public var isExpired: Bool {
        guard let expiresAt else { return false }
        return Date() >= expiresAt
    }

    public var honestQualityBadge: String {
        if isLossless {
            if let bitDepth, let sampleRateHz {
                let khz = Double(sampleRateHz) / 1000.0
                return String(format: "%@ %d-bit/%.1fkHz", codec.uppercased(), bitDepth, khz)
            }
            return "\(codec.uppercased()) Lossless"
        }
        if let bitrateKbps {
            return "\(codec.uppercased()) \(bitrateKbps)kbps"
        }
        return codec.uppercased()
    }
}

public struct SearchResults: Codable, Sendable {
    public var tracks: [Track]
    public var albums: [Album]
    public var artists: [Artist]

    public init(tracks: [Track] = [], albums: [Album] = [], artists: [Artist] = []) {
        self.tracks = tracks
        self.albums = albums
        self.artists = artists
    }

    public var isEmpty: Bool {
        tracks.isEmpty && albums.isEmpty && artists.isEmpty
    }
}

public enum RepeatMode: String, Codable, CaseIterable, Sendable {
    case off
    case all
    case one
}

public struct PlaybackSnapshot: Codable, Sendable {
    public var currentTrack: Track?
    public var streamDescriptor: StreamDescriptor?
    public var isPlaying: Bool
    public var position: TimeInterval
    public var duration: TimeInterval
    public var isBuffering: Bool
    public var queueCount: Int

    public init(
        currentTrack: Track? = nil,
        streamDescriptor: StreamDescriptor? = nil,
        isPlaying: Bool = false,
        position: TimeInterval = 0,
        duration: TimeInterval = 0,
        isBuffering: Bool = false,
        queueCount: Int = 0
    ) {
        self.currentTrack = currentTrack
        self.streamDescriptor = streamDescriptor
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
        self.isBuffering = isBuffering
        self.queueCount = queueCount
    }
}

public enum TextNormalizer {
    public static func normalize(_ text: String) -> String {
        var result = text.lowercased()
        let patterns = [
            #"\(feat\.?[^)]*\)"#,
            #"\[feat\.?[^\]]*\]"#,
            #"\s+feat\.?\s+.*$"#,
            #"\s+ft\.?\s+.*$"#,
            #"\((remaster(ed)?|official\s*(music\s*)?video|official\s*audio|lyric\s*video|lyrics|audio|hd|4k)[^)]*\)"#,
            #"\[(remaster(ed)?|official\s*(music\s*)?video|official\s*audio|lyric\s*video|lyrics|audio|hd|4k)[^\]]*\]"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
            }
        }
        result = result.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let allowed = result.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            return " "
        }
        let collapsed = String(allowed)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func primaryArtist(_ artists: String) -> String {
        let separators = [",", ";", "&", " feat.", " ft."]
        var first = artists
        for sep in separators {
            if let range = first.range(of: sep, options: .caseInsensitive) {
                first = String(first[..<range.lowerBound])
            }
        }
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
