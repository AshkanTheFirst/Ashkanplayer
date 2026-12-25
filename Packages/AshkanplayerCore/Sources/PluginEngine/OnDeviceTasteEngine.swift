import Foundation
import AshkanplayerCore

public final class OnDeviceTasteEngine: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [TasteEvent] = []

    public init(initialEvents: [TasteEvent] = []) {
        self.events = initialEvents
    }

    public func recordEvent(_ event: TasteEvent) {
        lock.withLock {
            events.append(event)
        }
    }

    public func loadEvents(_ loaded: [TasteEvent]) {
        lock.withLock {
            events = loaded
        }
    }

    public func allEvents() -> [TasteEvent] {
        lock.withLock { events }
    }

    /// Computes top artists using only events that are NOT excluded from taste profile.
    public func topArtists(limit: Int = 10) -> [String] {
        let filtered = lock.withLock {
            events.filter { !$0.excludedFromTasteProfile }
        }
        var scores: [String: (display: String, score: Double)] = [:]
        for event in filtered {
            let key = TextNormalizer.normalize(event.artist)
            guard !key.isEmpty else { continue }
            let weight: Double
            switch event.kind {
            case .like: weight = 4.0
            case .complete: weight = 3.0
            case .play: weight = 1.5
            case .searchSelect: weight = 2.0
            case .skip: weight = -1.5
            case .unlike: weight = -2.0
            }
            var entry = scores[key] ?? (display: event.artist, score: 0.0)
            entry.score += weight
            scores[key] = entry
        }
        return scores.values
            .filter { $0.score > 0 }
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map(\.display)
    }

    public func computePersonalWrapped(events overrideEvents: [TasteEvent]? = nil) -> ListeningStatsSummary {
        let source = overrideEvents ?? allEvents()
        let activeEvents = source.filter { !$0.excludedFromTasteProfile && ($0.kind == .play || $0.kind == .complete) }

        var artistStats: [String: (name: String, count: Int, seconds: Double)] = [:]
        var trackStats: [String: (title: String, artist: String, count: Int, seconds: Double)] = [:]
        var genreStats: [String: (name: String, count: Int, seconds: Double)] = [:]
        var hourBuckets = Array(repeating: 0, count: 24)
        var totalSeconds: Double = 0

        let calendar = Calendar.current
        for event in activeEvents {
            totalSeconds += max(0, event.durationListened)
            let hour = calendar.component(.hour, from: event.timestamp)
            if hourBuckets.indices.contains(hour) {
                hourBuckets[hour] += 1
            }

            let artistKey = TextNormalizer.normalize(event.artist)
            if !artistKey.isEmpty {
                var a = artistStats[artistKey] ?? (event.artist, 0, 0)
                a.count += 1
                a.seconds += event.durationListened
                artistStats[artistKey] = a
            }

            var t = trackStats[event.trackID] ?? (event.title, event.artist, 0, 0)
            t.count += 1
            t.seconds += event.durationListened
            trackStats[event.trackID] = t

            if let genre = event.genre, !genre.isEmpty {
                let gKey = genre.lowercased()
                var g = genreStats[gKey] ?? (genre, 0, 0)
                g.count += 1
                g.seconds += event.durationListened
                genreStats[gKey] = g
            }
        }

        let topArtists = artistStats.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.seconds > $1.seconds }
            .prefix(10)
            .map { RankedStatItem(name: $0.name, playCount: $0.count, totalMinutes: $0.seconds / 60.0) }

        let topTracks = trackStats.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.seconds > $1.seconds }
            .prefix(10)
            .map { RankedStatItem(name: $0.title, subtitle: $0.artist, playCount: $0.count, totalMinutes: $0.seconds / 60.0) }

        let topGenres = genreStats.values
            .sorted { $0.count > $1.count }
            .prefix(8)
            .map { RankedStatItem(name: $0.name, playCount: $0.count, totalMinutes: $0.seconds / 60.0) }

        let peakHour = hourBuckets.enumerated().max(by: { $0.element < $1.element }).flatMap { $0.element > 0 ? $0.offset : nil }

        return ListeningStatsSummary(
            totalMinutes: totalSeconds / 60.0,
            totalPlays: activeEvents.count,
            uniqueArtistsCount: artistStats.count,
            uniqueTracksCount: trackStats.count,
            topArtists: topArtists,
            topTracks: topTracks,
            topGenres: topGenres,
            peakListeningHour: peakHour
        )
    }
}
