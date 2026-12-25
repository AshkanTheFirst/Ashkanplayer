import Foundation
import AshkanplayerCore

public struct MergeResult: Sendable {
    public let mergedTracks: [Track]
    public let addedCount: Int
    public let skippedDuplicateCount: Int

    public init(mergedTracks: [Track], addedCount: Int, skippedDuplicateCount: Int) {
        self.mergedTracks = mergedTracks
        self.addedCount = addedCount
        self.skippedDuplicateCount = skippedDuplicateCount
    }
}

public enum PlaylistMergeService {
    /// Non-destructive merge: preserves all existing tracks in their exact order and appends
    /// only incoming tracks that are not duplicates by Spotify URI or normalized (title, artist).
    public static func merge(existing: [Track], incoming: [Track]) -> MergeResult {
        var result = existing
        var seenURIs = Set<String>()
        var seenKeys = Set<String>()

        for track in existing {
            if let uri = track.spotifyURI, !uri.isEmpty {
                seenURIs.insert(uri.lowercased())
            }
            seenKeys.insert(dedupKey(for: track))
        }

        var added = 0
        var skipped = 0
        for track in incoming {
            let uriMatch = track.spotifyURI.map { !$0.isEmpty && seenURIs.contains($0.lowercased()) } ?? false
            let key = dedupKey(for: track)
            if uriMatch || seenKeys.contains(key) {
                skipped += 1
                continue
            }
            result.append(track)
            if let uri = track.spotifyURI, !uri.isEmpty {
                seenURIs.insert(uri.lowercased())
            }
            seenKeys.insert(key)
            added += 1
        }

        return MergeResult(mergedTracks: result, addedCount: added, skippedDuplicateCount: skipped)
    }

    private static func dedupKey(for track: Track) -> String {
        let title = TextNormalizer.normalize(track.title)
        let artist = TextNormalizer.normalize(TextNormalizer.primaryArtist(track.artist))
        return "\(artist)::\(title)"
    }
}
