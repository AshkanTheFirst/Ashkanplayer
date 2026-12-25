import Foundation
import AshkanplayerCore

public final class JamendoPlugin: AudioSourcePlugin, @unchecked Sendable {
    public let id = "jamendo"
    public let name = "Jamendo FLAC"
    public let sourceKind: AudioSourceKind = .jamendo
    public let priority: Int = 20
    public let supportedQualities: [MediaQualityTier] = [.normal, .high, .veryHigh, .lossless]

    private let clientID: String
    private let session: URLSession
    private let baseURL: URL

    /// Uses a configurable Jamendo client ID (defaults to Jamendo's documented demo/public key).
    public init(
        clientID: String = "56d30c95",
        baseURL: URL = URL(string: "https://api.jamendo.com/v3.0")!,
        session: URLSession = .shared
    ) {
        self.clientID = clientID
        self.baseURL = baseURL
        self.session = session
    }

    public func search(query: String) async throws -> SearchResults {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return SearchResults() }

        var components = URLComponents(url: baseURL.appendingPathComponent("tracks"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "search", value: trimmed),
            URLQueryItem(name: "audioformat", value: "flac"),
            URLQueryItem(name: "include", value: "musicinfo")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }

        let decoded = try JSONDecoder().decode(JamendoResponse.self, from: data)
        let tracks = decoded.results.map { item in
            Track(
                id: "jamendo:\(item.id)",
                title: item.name,
                artist: item.artistName,
                artistID: item.artistID,
                album: item.albumName,
                albumID: item.albumID,
                duration: TimeInterval(item.duration ?? 0),
                artworkURL: (item.albumImage ?? item.image).flatMap(URL.init(string:)),
                sourceKind: .jamendo,
                sourceID: item.id,
                isFLACAvailable: item.audio != nil
            )
        }
        return SearchResults(tracks: tracks)
    }

    public func resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let audioFormat = preferredQuality == .lossless ? "flac" : "mp32"

        var components = URLComponents(url: baseURL.appendingPathComponent("tracks"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "id", value: track.sourceID),
            URLQueryItem(name: "audioformat", value: audioFormat)
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }

        let decoded = try JSONDecoder().decode(JamendoResponse.self, from: data)
        guard let first = decoded.results.first,
              let audioURLString = first.audio,
              let audioURL = URL(string: audioURLString) else {
            throw PluginError.streamNotFound(trackTitle: track.title)
        }

        let isFLAC = audioFormat == "flac" || audioURLString.lowercased().contains("flac")
        return StreamDescriptor(
            url: audioURL,
            codec: isFLAC ? "FLAC" : "MP3",
            bitrateKbps: isFLAC ? nil : 96,
            isLossless: isFLAC,
            bitDepth: isFLAC ? 16 : nil,
            sampleRateHz: isFLAC ? 44100 : nil,
            sourceKind: .jamendo,
            mimeType: isFLAC ? "audio/flac" : "audio/mpeg"
        )
    }
}

struct JamendoResponse: Decodable {
    let results: [JamendoTrack]
}

struct JamendoTrack: Decodable {
    let id: String
    let name: String
    let duration: Int?
    let artistID: String?
    let artistName: String
    let albumID: String?
    let albumName: String?
    let albumImage: String?
    let image: String?
    let audio: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case duration
        case artistID = "artist_id"
        case artistName = "artist_name"
        case albumID = "album_id"
        case albumName = "album_name"
        case albumImage = "album_image"
        case image
        case audio
    }
}
