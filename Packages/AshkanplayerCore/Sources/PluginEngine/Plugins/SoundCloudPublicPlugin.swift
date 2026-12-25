import Foundation
import AshkanplayerCore

/// Optional configurable public SoundCloud fallback plugin.
/// Requires a user-supplied client_id or custom proxy endpoint; fails gracefully when unconfigured.
public final class SoundCloudPublicPlugin: AudioSourcePlugin, @unchecked Sendable {
    public let id = "soundcloud-public"
    public let name = "SoundCloud Public"
    public let sourceKind: AudioSourceKind = .soundCloud
    public let priority: Int = 40
    public let supportedQualities: [MediaQualityTier] = [.low, .normal, .high]

    private let lock = NSLock()
    private var _clientID: String?
    private let session: URLSession
    private let apiBaseURL: URL

    public init(
        clientID: String? = nil,
        apiBaseURL: URL = URL(string: "https://api-v2.soundcloud.com")!,
        session: URLSession = .shared
    ) {
        self._clientID = clientID
        self.apiBaseURL = apiBaseURL
        self.session = session
    }

    public func updateClientID(_ clientID: String?) {
        lock.withLock { _clientID = clientID?.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private var activeClientID: String? {
        lock.withLock {
            guard let id = _clientID, !id.isEmpty else { return nil }
            return id
        }
    }

    public func search(query: String) async throws -> SearchResults {
        guard let clientID = activeClientID else {
            return SearchResults()
        }
        var components = URLComponents(url: apiBaseURL.appendingPathComponent("search/tracks"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let decoded = try JSONDecoder().decode(SoundCloudSearchResponse.self, from: data)
        let tracks = decoded.collection.map { item in
            Track(
                id: "sc:\(item.id)",
                title: item.title,
                artist: item.user?.username ?? "SoundCloud Artist",
                duration: TimeInterval(item.duration ?? 0) / 1000.0,
                artworkURL: item.artworkURL.flatMap(URL.init(string:)),
                sourceKind: .soundCloud,
                sourceID: String(item.id),
                isFLACAvailable: false
            )
        }
        return SearchResults(tracks: tracks)
    }

    public func resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        guard let clientID = activeClientID else {
            throw PluginError.streamNotFound(trackTitle: track.title)
        }
        var components = URLComponents(url: apiBaseURL.appendingPathComponent("tracks/\(track.sourceID)"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "client_id", value: clientID)]
        guard let url = components?.url else { throw PluginError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        let detail = try JSONDecoder().decode(SoundCloudTrackItem.self, from: data)
        guard let transcoding = detail.media?.transcodings.first(where: { $0.format?.protocolType == "progressive" })
                ?? detail.media?.transcodings.first,
              var transcodeComponents = URLComponents(string: transcoding.url) else {
            throw PluginError.streamNotFound(trackTitle: track.title)
        }
        transcodeComponents.queryItems = [URLQueryItem(name: "client_id", value: clientID)]
        guard let streamLookupURL = transcodeComponents.url else { throw PluginError.invalidURL }

        let (streamData, streamResp) = try await session.data(from: streamLookupURL)
        guard let streamHTTP = streamResp as? HTTPURLResponse, (200...299).contains(streamHTTP.statusCode) else {
            throw PluginError.httpError(statusCode: (streamResp as? HTTPURLResponse)?.statusCode ?? -1, url: streamLookupURL)
        }
        let resolved = try JSONDecoder().decode(SoundCloudStreamURLResponse.self, from: streamData)
        guard let playURL = URL(string: resolved.url) else {
            throw PluginError.invalidURL
        }

        return StreamDescriptor(
            url: playURL,
            codec: "MP3",
            bitrateKbps: 128,
            isLossless: false,
            sourceKind: .soundCloud,
            expiresAt: Date().addingTimeInterval(1800),
            mimeType: "audio/mpeg"
        )
    }
}

struct SoundCloudSearchResponse: Decodable {
    let collection: [SoundCloudTrackItem]
}

struct SoundCloudTrackItem: Decodable {
    let id: Int
    let title: String
    let duration: Int?
    let artworkURL: String?
    let user: SoundCloudUser?
    let media: SoundCloudMedia?

    enum CodingKeys: String, CodingKey {
        case id, title, duration, user, media
        case artworkURL = "artwork_url"
    }
}

struct SoundCloudUser: Decodable {
    let username: String
}

struct SoundCloudMedia: Decodable {
    let transcodings: [SoundCloudTranscoding]
}

struct SoundCloudTranscoding: Decodable {
    let url: String
    let format: SoundCloudFormat?
}

struct SoundCloudFormat: Decodable {
    let protocolType: String?
    let mimeType: String?

    enum CodingKeys: String, CodingKey {
        case protocolType = "protocol"
        case mimeType = "mime_type"
    }
}

struct SoundCloudStreamURLResponse: Decodable {
    let url: String
}
