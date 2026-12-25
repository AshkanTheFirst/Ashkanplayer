import Foundation
import AshkanplayerCore
import PluginEngine

public struct TrackMatchResult: Identifiable, Sendable {
    public var id: String { entry.id }
    public let entry: ImportedSpotifyEntry
    public let bestMatch: Track?
    public let confidence: Double // 0.0 ... 1.0
    public let alternatives: [Track]

    public var isHighConfidence: Bool {
        confidence >= 0.72 && bestMatch != nil
    }

    public init(entry: ImportedSpotifyEntry, bestMatch: Track?, confidence: Double, alternatives: [Track]) {
        self.entry = entry
        self.bestMatch = bestMatch
        self.confidence = confidence
        self.alternatives = alternatives
    }
}

public enum TrackMatcher {
    public static func match(_ entry: ImportedSpotifyEntry, candidates: [Track]) -> TrackMatchResult {
        guard !candidates.isEmpty else {
            return TrackMatchResult(entry: entry, bestMatch: nil, confidence: 0, alternatives: [])
        }

        let scored: [(track: Track, score: Double)] = candidates.map { candidate in
            (candidate, score(entry: entry, candidate: candidate))
        }.sorted { $0.score > $1.score }

        let top = scored[0]
        var mergedBest = top.track
        mergedBest.spotifyURI = entry.spotifyURI ?? mergedBest.spotifyURI
        mergedBest.isrc = entry.isrc ?? mergedBest.isrc

        let alternatives = Array(scored.dropFirst().prefix(4).map(\.track))
        return TrackMatchResult(
            entry: entry,
            bestMatch: mergedBest,
            confidence: top.score,
            alternatives: alternatives
        )
    }

    public static func score(entry: ImportedSpotifyEntry, candidate: Track) -> Double {
        // Exact ISRC match is definitive.
        if let eISRC = entry.isrc?.trimmingCharacters(in: .whitespacesAndNewlines), !eISRC.isEmpty,
           let cISRC = candidate.isrc?.trimmingCharacters(in: .whitespacesAndNewlines), !cISRC.isEmpty,
           eISRC.caseInsensitiveCompare(cISRC) == .orderedSame {
            return 1.0
        }

        let eTitle = TextNormalizer.normalize(entry.title)
        let cTitle = TextNormalizer.normalize(candidate.title)
        let eArtist = TextNormalizer.normalize(TextNormalizer.primaryArtist(entry.artist))
        let cArtist = TextNormalizer.normalize(TextNormalizer.primaryArtist(candidate.artist))

        let titleScore = tokenSimilarity(eTitle, cTitle)
        let artistScore = tokenSimilarity(eArtist, cArtist)

        var total = titleScore * 0.50 + artistScore * 0.30

        if let eDuration = entry.durationSeconds, eDuration > 0, candidate.duration > 0 {
            let diff = abs(eDuration - candidate.duration)
            if diff <= 3.0 {
                total += 0.20
            } else if diff <= 10.0 {
                total += 0.12
            } else if diff <= 25.0 {
                total += 0.04
            } else if diff >= 60.0 {
                total -= 0.15
            }
        } else {
            total += 0.08
        }

        return max(0.0, min(1.0, total))
    }

    public static func matchBatch(
        entries: [ImportedSpotifyEntry],
        using registry: PluginRegistry,
        onProgress: ((Int, Int) -> Void)? = nil
    ) async -> [TrackMatchResult] {
        var results: [TrackMatchResult] = []
        results.reserveCapacity(entries.count)

        for (idx, entry) in entries.enumerated() {
            let primaryArtist = TextNormalizer.primaryArtist(entry.artist)
            let query = "\(primaryArtist) \(entry.title)"
            let searchResults = await registry.searchAll(query: query)
            results.append(match(entry, candidates: searchResults.tracks))
            onProgress?(idx + 1, entries.count)
        }
        return results
    }

    private static func tokenSimilarity(_ lhs: String, _ rhs: String) -> Double {
        if lhs.isEmpty || rhs.isEmpty { return 0.0 }
        if lhs == rhs { return 1.0 }
        if lhs.contains(rhs) || rhs.contains(lhs) { return 0.85 }

        let lTokens = Set(lhs.split(separator: " ").map(String.init))
        let rTokens = Set(rhs.split(separator: " ").map(String.init))
        guard !lTokens.isEmpty, !rTokens.isEmpty else { return 0.0 }
        let intersection = lTokens.intersection(rTokens).count
        let union = lTokens.union(rTokens).count
        return Double(intersection) / Double(union)
    }
}
