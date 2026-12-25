import Foundation
import AshkanplayerCore

public enum SmartShuffleEngine {
    /// Builds a shuffled queue supporting:
    /// - `fewerRepeats`: demotes recently played track IDs behind fresh tracks.
    /// - `smartShuffle`: interleaves recommended tracks evenly through the playlist rather than clustering them.
    public static func buildQueue(
        tracks: [Track],
        recommendations: [Track],
        smartShuffle: Bool,
        fewerRepeats: Bool,
        recentTrackIDs: Set<String>
    ) -> [Track] {
        guard !tracks.isEmpty else {
            return smartShuffle ? recommendations : []
        }

        let orderedBase: [Track]
        if fewerRepeats {
            let fresh = tracks.filter { !recentTrackIDs.contains($0.id) }.shuffled()
            let recent = tracks.filter { recentTrackIDs.contains($0.id) }.shuffled()
            orderedBase = fresh + recent
        } else {
            orderedBase = tracks.shuffled()
        }

        guard smartShuffle, !recommendations.isEmpty else {
            return orderedBase
        }

        let existingIDs = Set(orderedBase.map(\.id))
        let uniqueRecs = recommendations.filter { !existingIDs.contains($0.id) }
        guard !uniqueRecs.isEmpty else {
            return orderedBase
        }

        // Interleave one recommendation every 2–3 base tracks so the playlist retains its identity.
        var output: [Track] = []
        var recIndex = 0
        for (idx, track) in orderedBase.enumerated() {
            output.append(track)
            if (idx + 1) % 2 == 0 && recIndex < uniqueRecs.count {
                output.append(uniqueRecs[recIndex])
                recIndex += 1
            }
        }
        if recIndex < uniqueRecs.count {
            output.append(contentsOf: uniqueRecs[recIndex...])
        }
        return output
    }
}
