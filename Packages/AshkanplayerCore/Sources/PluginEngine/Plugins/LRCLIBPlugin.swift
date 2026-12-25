import Foundation
import AshkanplayerCore

public final class LRCLIBPlugin: LyricsPlugin, @unchecked Sendable {
    public let id = "lrclib"
    private let baseURL: URL
    private let session: URLSession
    private let cacheManager: StorageCacheManager?

    public init(
        baseURL: URL = URL(string: "https://lrclib.net/api")!,
        session: URLSession = .shared,
        cacheManager: StorageCacheManager? = nil
    ) {
        self.baseURL = baseURL
        self.session = session
        self.cacheManager = cacheManager
    }

    public func fetchLyrics(
        title: String,
        artist: String,
        album: String? = nil,
        duration: TimeInterval? = nil
    ) async throws -> LyricDocument? {
        let cleanTitle = TextNormalizer.normalize(title).isEmpty ? title : title
        let primaryArtist = TextNormalizer.primaryArtist(artist)
        let cacheKey = "\(TextNormalizer.normalize(primaryArtist))_\(TextNormalizer.normalize(cleanTitle)).json"

        if let cachedData = cacheManager?.readCacheFile(category: .lyrics, key: cacheKey),
           let cachedDoc = try? JSONDecoder().decode(LyricDocument.self, from: cachedData) {
            return cachedDoc
        }

        // 1. Exact match via /api/get
        if let exact = try await fetchExact(title: cleanTitle, artist: primaryArtist, album: album, duration: duration) {
            persistCache(exact, key: cacheKey)
            return exact
        }

        // 2. Fallback via /api/search
        if let searched = try await fetchSearch(title: cleanTitle, artist: primaryArtist, duration: duration) {
            persistCache(searched, key: cacheKey)
            return searched
        }

        return nil
    }

    private func fetchExact(
        title: String,
        artist: String,
        album: String?,
        duration: TimeInterval?
    ) async throws -> LyricDocument? {
        var components = URLComponents(url: baseURL.appendingPathComponent("get"), resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if let album, !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if let duration, duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("Ashkanplayer/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { return nil }
        if http.statusCode == 404 { return nil }
        guard (200...299).contains(http.statusCode) else { return nil }

        let entry = try JSONDecoder().decode(LRCLIBEntry.self, from: data)
        return convertEntry(entry)
    }

    private func fetchSearch(title: String, artist: String, duration: TimeInterval?) async throws -> LyricDocument? {
        var components = URLComponents(url: baseURL.appendingPathComponent("search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("Ashkanplayer/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return nil
        }

        let entries = try JSONDecoder().decode([LRCLIBEntry].self, from: data)
        guard !entries.isEmpty else { return nil }

        // Prefer synced lyrics and closest duration.
        let sorted = entries.sorted { lhs, rhs in
            let lSynced = !(lhs.syncedLyrics ?? "").isEmpty
            let rSynced = !(rhs.syncedLyrics ?? "").isEmpty
            if lSynced != rSynced { return lSynced }
            if let duration, duration > 0 {
                let lDiff = abs((lhs.duration ?? duration) - duration)
                let rDiff = abs((rhs.duration ?? duration) - duration)
                return lDiff < rDiff
            }
            return false
        }

        guard let best = sorted.first else { return nil }
        return convertEntry(best)
    }

    private func convertEntry(_ entry: LRCLIBEntry) -> LyricDocument? {
        if let synced = entry.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LRCParser.parse(synced, plainFallback: entry.plainLyrics, source: "LRCLIB")
        }
        if let plain = entry.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LRCParser.parse("", plainFallback: plain, source: "LRCLIB")
        }
        return nil
    }

    private func persistCache(_ doc: LyricDocument, key: String) {
        guard let cacheManager, let encoded = try? JSONEncoder().encode(doc) else { return }
        _ = try? cacheManager.writeCacheFile(category: .lyrics, key: key, data: encoded)
    }
}

struct LRCLIBEntry: Decodable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let duration: Double?
    let plainLyrics: String?
    let syncedLyrics: String?
}
