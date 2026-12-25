import Foundation
import AshkanplayerCore

public struct CanonicalRecordingMetadata: Codable, Sendable {
    public let musicBrainzID: String
    public let title: String
    public let artist: String
    public let album: String?
    public let duration: TimeInterval?
    public let isrc: String?

    public init(
        musicBrainzID: String,
        title: String,
        artist: String,
        album: String? = nil,
        duration: TimeInterval? = nil,
        isrc: String? = nil
    ) {
        self.musicBrainzID = musicBrainzID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.isrc = isrc
    }
}

public final class MusicBrainzPlugin: @unchecked Sendable {
    private let baseURL: URL
    private let session: URLSession
    private let userAgent = "Ashkanplayer/1.0 (https://github.com/ashkan/ashkanplayer)"

    public init(
        baseURL: URL = URL(string: "https://musicbrainz.org/ws/2")!,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    public func lookupRecording(title: String, artist: String, limit: Int = 5) async throws -> [CanonicalRecordingMetadata] {
        let query = "recording:\"\(title)\" AND artist:\"\(artist)\""
        var components = URLComponents(url: baseURL.appendingPathComponent("recording"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "fmt", value: "json"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }

        let decoded = try JSONDecoder().decode(MusicBrainzRecordingSearchResponse.self, from: data)
        return (decoded.recordings ?? []).map { rec in
            let artistName = rec.artistCredit?.first?.name ?? artist
            let albumTitle = rec.releases?.first?.title
            return CanonicalRecordingMetadata(
                musicBrainzID: rec.id,
                title: rec.title,
                artist: artistName,
                album: albumTitle,
                duration: rec.length.map { TimeInterval($0) / 1000.0 },
                isrc: rec.isrcs?.first
            )
        }
    }
}

struct MusicBrainzRecordingSearchResponse: Decodable {
    let recordings: [MusicBrainzRecording]?
}

struct MusicBrainzRecording: Decodable {
    let id: String
    let title: String
    let length: Int?
    let artistCredit: [MusicBrainzArtistCredit]?
    let releases: [MusicBrainzRelease]?
    let isrcs: [String]?

    enum CodingKeys: String, CodingKey {
        case id, title, length, releases, isrcs
        case artistCredit = "artist-credit"
    }
}

struct MusicBrainzArtistCredit: Decodable {
    let name: String
}

struct MusicBrainzRelease: Decodable {
    let title: String
}
