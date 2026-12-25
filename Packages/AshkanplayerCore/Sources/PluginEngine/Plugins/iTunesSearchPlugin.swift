import Foundation
import AshkanplayerCore

public final class iTunesSearchPlugin: MetadataProvider, @unchecked Sendable {
    public let sourceKind: AudioSourceKind = .youtubeMusic
    private let baseURL: URL
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: "https://itunes.apple.com")!,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    public func search(query: String, filter: AudioSourceKind? = nil) async throws -> SearchResults {
        var components = URLComponents(url: baseURL.appendingPathComponent("search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "20")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let decoded = try JSONDecoder().decode(iTunesSearchResponse.self, from: data)
        let tracks = decoded.results.map { item in
            let highResArt = item.artworkUrl100?
                .replacingOccurrences(of: "100x100bb", with: "600x600bb")
                .replacingOccurrences(of: "100x100", with: "600x600")
            return Track(
                id: "itunes:\(item.trackId)",
                title: item.trackName,
                artist: item.artistName,
                artistID: item.artistId.map(String.init),
                album: item.collectionName,
                albumID: item.collectionId.map(String.init),
                duration: TimeInterval(item.trackTimeMillis ?? 0) / 1000.0,
                artworkURL: highResArt.flatMap(URL.init(string:)),
                sourceKind: .youtubeMusic,
                sourceID: "\(item.artistName) \(item.trackName)",
                releaseYear: item.releaseDate.flatMap { Int($0.prefix(4)) },
                explicit: item.trackExplicitness == "explicit"
            )
        }
        return SearchResults(tracks: tracks)
    }

    public func lookupArtwork(title: String, artist: String) async -> URL? {
        let results = try? await search(query: "\(artist) \(title)")
        return results?.tracks.first?.artworkURL
    }
}

struct iTunesSearchResponse: Decodable {
    let results: [iTunesTrackItem]
}

struct iTunesTrackItem: Decodable {
    let trackId: Int
    let trackName: String
    let artistName: String
    let artistId: Int?
    let collectionName: String?
    let collectionId: Int?
    let trackTimeMillis: Int?
    let artworkUrl100: String?
    let releaseDate: String?
    let trackExplicitness: String?
}
