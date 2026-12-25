import Foundation

#if canImport(SwiftData)
import SwiftData

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class LikedTrackRecord {
    @Attribute(.unique) public var trackID: String
    public var title: String
    public var artist: String
    public var artistID: String?
    public var album: String?
    public var albumID: String?
    public var duration: TimeInterval
    public var artworkURLString: String?
    public var sourceKindRaw: String
    public var sourceID: String
    public var isrc: String?
    public var spotifyURI: String?
    public var isFLACAvailable: Bool
    public var likedAt: Date

    public init(from track: Track, likedAt: Date = Date()) {
        self.trackID = track.id
        self.title = track.title
        self.artist = track.artist
        self.artistID = track.artistID
        self.album = track.album
        self.albumID = track.albumID
        self.duration = track.duration
        self.artworkURLString = track.artworkURL?.absoluteString
        self.sourceKindRaw = track.sourceKind.rawValue
        self.sourceID = track.sourceID
        self.isrc = track.isrc
        self.spotifyURI = track.spotifyURI
        self.isFLACAvailable = track.isFLACAvailable
        self.likedAt = likedAt
    }

    public func toTrack() -> Track {
        Track(
            id: trackID,
            title: title,
            artist: artist,
            artistID: artistID,
            album: album,
            albumID: albumID,
            duration: duration,
            artworkURL: artworkURLString.flatMap(URL.init(string:)),
            sourceKind: AudioSourceKind(rawValue: sourceKindRaw) ?? .youtubeMusic,
            sourceID: sourceID,
            isrc: isrc,
            spotifyURI: spotifyURI,
            isFLACAvailable: isFLACAvailable
        )
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class PlaylistRecord {
    @Attribute(.unique) public var playlistID: String
    public var name: String
    public var descriptionText: String
    public var coverURLString: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var excludedFromTasteProfile: Bool
    public var spotifySourceURL: String?

    @Relationship(deleteRule: .cascade, inverse: \PlaylistTrackEntry.playlist)
    public var entries: [PlaylistTrackEntry] = []

    public init(
        playlistID: String = UUID().uuidString,
        name: String,
        descriptionText: String = "",
        coverURLString: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        excludedFromTasteProfile: Bool = false,
        spotifySourceURL: String? = nil
    ) {
        self.playlistID = playlistID
        self.name = name
        self.descriptionText = descriptionText
        self.coverURLString = coverURLString
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.excludedFromTasteProfile = excludedFromTasteProfile
        self.spotifySourceURL = spotifySourceURL
    }

    public func toPlaylist() -> Playlist {
        let sortedTracks = entries.sorted(by: { $0.orderIndex < $1.orderIndex }).map { $0.toTrack() }
        return Playlist(
            id: playlistID,
            name: name,
            descriptionText: descriptionText,
            coverURL: coverURLString.flatMap(URL.init(string:)),
            tracks: sortedTracks,
            createdAt: createdAt,
            updatedAt: updatedAt,
            excludedFromTasteProfile: excludedFromTasteProfile,
            spotifySourceURL: spotifySourceURL
        )
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class PlaylistTrackEntry {
    public var orderIndex: Int
    public var trackID: String
    public var title: String
    public var artist: String
    public var artistID: String?
    public var album: String?
    public var albumID: String?
    public var duration: TimeInterval
    public var artworkURLString: String?
    public var sourceKindRaw: String
    public var sourceID: String
    public var isrc: String?
    public var spotifyURI: String?
    public var isFLACAvailable: Bool
    public var addedAt: Date
    public var playlist: PlaylistRecord?

    public init(orderIndex: Int, track: Track, addedAt: Date = Date(), playlist: PlaylistRecord? = nil) {
        self.orderIndex = orderIndex
        self.trackID = track.id
        self.title = track.title
        self.artist = track.artist
        self.artistID = track.artistID
        self.album = track.album
        self.albumID = track.albumID
        self.duration = track.duration
        self.artworkURLString = track.artworkURL?.absoluteString
        self.sourceKindRaw = track.sourceKind.rawValue
        self.sourceID = track.sourceID
        self.isrc = track.isrc
        self.spotifyURI = track.spotifyURI
        self.isFLACAvailable = track.isFLACAvailable
        self.addedAt = addedAt
        self.playlist = playlist
    }

    public func toTrack() -> Track {
        Track(
            id: trackID,
            title: title,
            artist: artist,
            artistID: artistID,
            album: album,
            albumID: albumID,
            duration: duration,
            artworkURL: artworkURLString.flatMap(URL.init(string:)),
            sourceKind: AudioSourceKind(rawValue: sourceKindRaw) ?? .youtubeMusic,
            sourceID: sourceID,
            isrc: isrc,
            spotifyURI: spotifyURI,
            isFLACAvailable: isFLACAvailable
        )
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class DownloadedTrackRecord {
    @Attribute(.unique) public var trackID: String
    public var title: String
    public var artist: String
    public var album: String?
    public var duration: TimeInterval
    public var localFilename: String
    public var codec: String
    public var bitrateKbps: Int?
    public var isLossless: Bool
    public var fileSizeBytes: Int64
    public var downloadedAt: Date

    public init(
        trackID: String,
        title: String,
        artist: String,
        album: String? = nil,
        duration: TimeInterval,
        localFilename: String,
        codec: String,
        bitrateKbps: Int? = nil,
        isLossless: Bool,
        fileSizeBytes: Int64,
        downloadedAt: Date = Date()
    ) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.localFilename = localFilename
        self.codec = codec
        self.bitrateKbps = bitrateKbps
        self.isLossless = isLossless
        self.fileSizeBytes = fileSizeBytes
        self.downloadedAt = downloadedAt
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class ListeningHistoryRecord {
    @Attribute(.unique) public var eventID: String
    public var trackID: String
    public var title: String
    public var artist: String
    public var genre: String?
    public var kindRaw: String
    public var durationListened: TimeInterval
    public var timestamp: Date
    public var excludedFromTasteProfile: Bool

    public init(from event: TasteEvent) {
        self.eventID = event.id
        self.trackID = event.trackID
        self.title = event.title
        self.artist = event.artist
        self.genre = event.genre
        self.kindRaw = event.kind.rawValue
        self.durationListened = event.durationListened
        self.timestamp = event.timestamp
        self.excludedFromTasteProfile = event.excludedFromTasteProfile
    }

    public func toTasteEvent() -> TasteEvent {
        TasteEvent(
            id: eventID,
            trackID: trackID,
            title: title,
            artist: artist,
            genre: genre,
            kind: TasteEvent.Kind(rawValue: kindRaw) ?? .play,
            durationListened: durationListened,
            timestamp: timestamp,
            excludedFromTasteProfile: excludedFromTasteProfile
        )
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class TasteAffinityRecord {
    @Attribute(.unique) public var artistKey: String
    public var artistName: String
    public var score: Double
    public var lastUpdated: Date

    public init(artistKey: String, artistName: String, score: Double, lastUpdated: Date = Date()) {
        self.artistKey = artistKey
        self.artistName = artistName
        self.score = score
        self.lastUpdated = lastUpdated
    }
}

@available(iOS 18.0, macOS 14.0, *)
@Model
public final class PluginInstanceRecord {
    @Attribute(.unique) public var instanceID: String
    public var name: String
    public var baseURLString: String
    public var kindRaw: String
    public var isEnabled: Bool
    public var priority: Int

    public init(
        instanceID: String = UUID().uuidString,
        name: String,
        baseURLString: String,
        kindRaw: String,
        isEnabled: Bool = true,
        priority: Int = 0
    ) {
        self.instanceID = instanceID
        self.name = name
        self.baseURLString = baseURLString
        self.kindRaw = kindRaw
        self.isEnabled = isEnabled
        self.priority = priority
    }
}
#endif
