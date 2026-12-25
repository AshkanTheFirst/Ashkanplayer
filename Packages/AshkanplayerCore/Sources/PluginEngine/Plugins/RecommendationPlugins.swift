import Foundation
import AshkanplayerCore

public struct HomeShelf: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let tracks: [Track]

    public init(id: String = UUID().uuidString, title: String, subtitle: String? = nil, tracks: [Track]) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.tracks = tracks
    }
}

public final class ListenBrainzPlugin: RecommendationPlugin, @unchecked Sendable {
    public let id = "listenbrainz"
    private let baseURL: URL
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: "https://api.listenbrainz.org/1")!,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetchTrending(limit: Int = 12) async throws -> [Track] {
        var components = URLComponents(url: baseURL.appendingPathComponent("stats/sitewide/recordings"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "range", value: "week"), URLQueryItem(name: "count", value: String(limit))]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let decoded = try JSONDecoder().decode(ListenBrainzRecordingsResponse.self, from: data)
        return (decoded.payload?.recordings ?? []).prefix(limit).map { rec in
            let title = rec.trackName ?? "Unknown Track"
            let artist = rec.artistName ?? "Unknown Artist"
            return Track(
                id: "lb:\(rec.recordingMBID ?? UUID().uuidString)",
                title: title,
                artist: artist,
                sourceKind: .youtubeMusic,
                sourceID: "\(artist) \(title)"
            )
        }
    }

    public func fetchSimilarTracks(seed: Track, limit: Int = 10) async throws -> [Track] {
        let encodedArtist = seed.artist.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? seed.artist
        let urlString = "\(baseURL.absoluteString)/explore/lb-radio?prompt=artist:(\(encodedArtist))&mode=easy"
        guard let url = URL(string: urlString) else { throw PluginError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let decoded = try JSONDecoder().decode(ListenBrainzRadioResponse.self, from: data)
        return (decoded.payload?.jspf?.playlist?.track ?? []).prefix(limit).compactMap { item in
            guard let title = item.title else { return nil }
            let artist = item.creator ?? seed.artist
            return Track(
                id: "lb-radio:\(UUID().uuidString)",
                title: title,
                artist: artist,
                album: item.album,
                duration: TimeInterval(item.duration ?? 0) / 1000.0,
                sourceKind: .youtubeMusic,
                sourceID: "\(artist) \(title)"
            )
        }
    }
}

public final class DeezeriTunesChartPlugin: RecommendationPlugin, @unchecked Sendable {
    public let id = "charts"
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchTrending(limit: Int = 15) async throws -> [Track] {
        guard let url = URL(string: "https://api.deezer.com/chart/0/tracks?limit=\(limit)") else {
            throw PluginError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let decoded = try JSONDecoder().decode(DeezerChartResponse.self, from: data)
        return decoded.data.map { item in
            let art = (item.album?.coverBig ?? item.album?.coverMedium).flatMap(URL.init(string:))
            return Track(
                id: "itunes:dz-\(item.id)",
                title: item.title,
                artist: item.artist?.name ?? "Unknown Artist",
                album: item.album?.title,
                duration: TimeInterval(item.duration ?? 0),
                artworkURL: art,
                sourceKind: .youtubeMusic,
                sourceID: "\(item.artist?.name ?? "") \(item.title)"
            )
        }
    }

    public func fetchSimilarTracks(seed: Track, limit: Int = 10) async throws -> [Track] {
        return []
    }
}

public actor RecommendationCoordinator {
    private let registry: PluginRegistry
    private let listenBrainz: ListenBrainzPlugin
    private let charts: DeezeriTunesChartPlugin

    public init(
        registry: PluginRegistry,
        listenBrainz: ListenBrainzPlugin = ListenBrainzPlugin(),
        charts: DeezeriTunesChartPlugin = DeezeriTunesChartPlugin()
    ) {
        self.registry = registry
        self.listenBrainz = listenBrainz
        self.charts = charts
    }

    public static func daylistTitle(for date: Date = Date()) -> (title: String, subtitle: String) {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<11:
            return ("Morning Focus Mix", "Energizing picks to start your day")
        case 11..<16:
            return ("Midday Flow", "Fresh tracks matched to your rhythm")
        case 16..<21:
            return ("Golden Hour Vibes", "Warm grooves for your evening")
        default:
            return ("Chill Late Night Mix", "Atmospheric sounds for unwinding")
        }
    }

    public func buildHomeShelves(tasteEngine: OnDeviceTasteEngine) async -> [HomeShelf] {
        var shelves: [HomeShelf] = []
        let topArtists = tasteEngine.topArtists(limit: 3)
        let daylist = Self.daylistTitle()

        if let seedArtist = topArtists.first {
            let results = await registry.searchAll(query: seedArtist, filter: .youtubeMusic)
            if !results.tracks.isEmpty {
                shelves.append(HomeShelf(
                    id: "made-for-you",
                    title: "Made For You",
                    subtitle: "Inspired by \(seedArtist)",
                    tracks: Array(results.tracks.prefix(10))
                ))
            }
        }

        if let trending = try? await charts.fetchTrending(limit: 12), !trending.isEmpty {
            shelves.append(HomeShelf(
                id: "daylist",
                title: daylist.title,
                subtitle: daylist.subtitle,
                tracks: Array(trending.prefix(8))
            ))
            shelves.append(HomeShelf(
                id: "trending",
                title: "Trending Charts",
                subtitle: "Most played right now",
                tracks: trending
            ))
        } else if let lbTrending = try? await listenBrainz.fetchTrending(limit: 12), !lbTrending.isEmpty {
            shelves.append(HomeShelf(
                id: "trending-lb",
                title: "Recommended for Today",
                subtitle: "Curated from ListenBrainz",
                tracks: lbTrending
            ))
        }

        return shelves
    }

    public func fetchRadioContinuation(seed: Track) async throws -> [Track] {
        if seed.sourceKind == .youtubeMusic, !seed.id.hasPrefix("itunes:") {
            if let related = try? await registry.pipedPlugin.fetchRelatedTracks(videoID: seed.sourceID), !related.isEmpty {
                return related
            }
        }
        if let similar = try? await listenBrainz.fetchSimilarTracks(seed: seed, limit: 10), !similar.isEmpty {
            return similar
        }
        let search = await registry.searchAll(query: seed.artist, filter: .youtubeMusic)
        return search.tracks.filter { $0.id != seed.id }
    }
}

// MARK: - Wire Models

struct ListenBrainzRecordingsResponse: Decodable {
    let payload: ListenBrainzRecordingsPayload?
}

struct ListenBrainzRecordingsPayload: Decodable {
    let recordings: [ListenBrainzRecordingItem]?
}

struct ListenBrainzRecordingItem: Decodable {
    let trackName: String?
    let artistName: String?
    let recordingMBID: String?

    enum CodingKeys: String, CodingKey {
        case trackName = "track_name"
        case artistName = "artist_name"
        case recordingMBID = "recording_mbid"
    }
}

struct ListenBrainzRadioResponse: Decodable {
    let payload: ListenBrainzRadioPayload?
}

struct ListenBrainzRadioPayload: Decodable {
    let jspf: ListenBrainzJSPF?
}

struct ListenBrainzJSPF: Decodable {
    let playlist: ListenBrainzPlaylist?
}

struct ListenBrainzPlaylist: Decodable {
    let track: [ListenBrainzRadioTrack]?
}

struct ListenBrainzRadioTrack: Decodable {
    let title: String?
    let creator: String?
    let album: String?
    let duration: Int?
}

struct DeezerChartResponse: Decodable {
    let data: [DeezerTrackItem]
}

struct DeezerTrackItem: Decodable {
    let id: Int
    let title: String
    let duration: Int?
    let artist: DeezerArtist?
    let album: DeezerAlbum?
}

struct DeezerArtist: Decodable {
    let name: String
}

struct DeezerAlbum: Decodable {
    let title: String?
    let coverMedium: String?
    let coverBig: String?

    enum CodingKeys: String, CodingKey {
        case title
        case coverMedium = "cover_medium"
        case coverBig = "cover_big"
    }
}
