import Foundation
import AshkanplayerCore

public final class PipedInvidiousPlugin: AudioSourcePlugin, @unchecked Sendable {
    public let id = "piped-invidious"
    public let name = "Piped / Invidious (YT Music)"
    public let sourceKind: AudioSourceKind = .youtubeMusic
    public let priority: Int = 10
    public let supportedQualities: [MediaQualityTier] = [.low, .normal, .high, .veryHigh]

    private let lock = NSLock()
    private var _instances: [URL]
    private let session: URLSession
    private let perRequestTimeout: TimeInterval

    public var instances: [URL] {
        get { lock.withLock { _instances } }
        set { lock.withLock { _instances = newValue } }
    }

    public init(
        instances: [URL] = UserPlaybackSettings.defaultPipedInstances.compactMap(URL.init(string:)),
        session: URLSession = .shared,
        perRequestTimeout: TimeInterval = 6.0
    ) {
        self._instances = instances
        self.session = session
        self.perRequestTimeout = perRequestTimeout
    }

    public func updateInstances(_ urls: [URL]) {
        lock.withLock {
            _instances = urls
        }
    }

    public func search(query: String) async throws -> SearchResults {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return SearchResults() }

        let currentInstances = instances
        guard !currentInstances.isEmpty else {
            throw PluginError.allInstancesFailed(lastError: "No Piped/Invidious instances configured.")
        }

        var lastError = "Unknown error"
        for baseURL in currentInstances {
            do {
                if isLikelyInvidious(baseURL) {
                    return try await searchInvidious(baseURL: baseURL, query: trimmed)
                } else {
                    return try await searchPiped(baseURL: baseURL, query: trimmed)
                }
            } catch {
                lastError = error.localizedDescription
                continue
            }
        }
        throw PluginError.allInstancesFailed(lastError: lastError)
    }

    public func resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let currentInstances = instances
        guard !currentInstances.isEmpty else {
            throw PluginError.allInstancesFailed(lastError: "No Piped/Invidious instances configured.")
        }

        var lastError = "Unknown error"
        for baseURL in currentInstances {
            do {
                if isLikelyInvidious(baseURL) {
                    return try await resolveInvidiousStream(baseURL: baseURL, videoID: track.sourceID, preferredQuality: preferredQuality)
                } else {
                    return try await resolvePipedStream(baseURL: baseURL, videoID: track.sourceID, preferredQuality: preferredQuality)
                }
            } catch {
                lastError = error.localizedDescription
                continue
            }
        }
        throw PluginError.allInstancesFailed(lastError: lastError)
    }

    public func fetchRelatedTracks(videoID: String) async throws -> [Track] {
        var lastError = "Unknown error"
        for baseURL in instances {
            guard !isLikelyInvidious(baseURL) else { continue }
            do {
                let data = try await performGET(url: baseURL.appendingPathComponent("streams/\(videoID)"))
                let response = try JSONDecoder().decode(PipedStreamsResponse.self, from: data)
                return (response.relatedStreams ?? []).compactMap { item in
                    guard let id = Self.extractVideoID(from: item.url),
                          let title = item.title else { return nil }
                    return Track(
                        id: "yt:\(id)",
                        title: title,
                        artist: item.uploaderName ?? "Unknown Artist",
                        duration: TimeInterval(item.duration ?? 0),
                        artworkURL: item.thumbnail.flatMap(URL.init(string:)),
                        sourceKind: .youtubeMusic,
                        sourceID: id
                    )
                }
            } catch {
                lastError = error.localizedDescription
            }
        }
        throw PluginError.allInstancesFailed(lastError: lastError)
    }

    public func healthCheck(baseURL: URL) async -> InstanceHealthResult {
        let start = Date()
        do {
            let probePath = isLikelyInvidious(baseURL) ? "api/v1/stats" : "streams/dQw4w9WgXcQ"
            let url = baseURL.appendingPathComponent(probePath)
            _ = try await performGET(url: url)
            let latency = Int(Date().timeIntervalSince(start) * 1000)
            return InstanceHealthResult(baseURL: baseURL, isHealthy: true, latencyMs: latency, errorMessage: nil)
        } catch {
            return InstanceHealthResult(baseURL: baseURL, isHealthy: false, latencyMs: nil, errorMessage: error.localizedDescription)
        }
    }

    // MARK: - Piped

    private func searchPiped(baseURL: URL, query: String) async throws -> SearchResults {
        var components = URLComponents(url: baseURL.appendingPathComponent("search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "filter", value: "music_songs")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let data = try await performGET(url: url)
        let response = try JSONDecoder().decode(PipedSearchResponse.self, from: data)

        let tracks = response.items.compactMap { item -> Track? in
            guard let id = Self.extractVideoID(from: item.url),
                  let title = item.title else { return nil }
            return Track(
                id: "yt:\(id)",
                title: title,
                artist: item.uploaderName ?? "Unknown Artist",
                duration: TimeInterval(item.duration ?? 0),
                artworkURL: item.thumbnail.flatMap(URL.init(string:)),
                sourceKind: .youtubeMusic,
                sourceID: id
            )
        }
        return SearchResults(tracks: tracks)
    }

    private func resolvePipedStream(baseURL: URL, videoID: String, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let url = baseURL.appendingPathComponent("streams/\(videoID)")
        let data = try await performGET(url: url)
        let response = try JSONDecoder().decode(PipedStreamsResponse.self, from: data)

        guard let chosen = Self.selectBestAudioStream(
            from: response.audioStreams,
            preferredQuality: preferredQuality
        ), let streamURL = URL(string: chosen.url) else {
            throw PluginError.streamNotFound(trackTitle: videoID)
        }

        let bitrateKbps = chosen.bitrate.map { $0 >= 1000 ? $0 / 1000 : $0 }
        let codec = Self.normalizedCodec(codec: chosen.codec, mimeType: chosen.mimeType)
        // Honest fallback: Piped streams are lossy Opus/AAC; never mark them lossless.
        return StreamDescriptor(
            url: streamURL,
            codec: codec,
            bitrateKbps: bitrateKbps,
            isLossless: false,
            sourceKind: .youtubeMusic,
            expiresAt: Date().addingTimeInterval(4 * 3600),
            mimeType: chosen.mimeType
        )
    }

    // MARK: - Invidious

    private func searchInvidious(baseURL: URL, query: String) async throws -> SearchResults {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/v1/search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "video")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let data = try await performGET(url: url)
        let items = try JSONDecoder().decode([InvidiousSearchItem].self, from: data)

        let tracks = items.compactMap { item -> Track? in
            let thumb = item.videoThumbnails?.first?.url.flatMap(URL.init(string:))
            return Track(
                id: "yt:\(item.videoId)",
                title: item.title,
                artist: item.author ?? "Unknown Artist",
                duration: TimeInterval(item.lengthSeconds ?? 0),
                artworkURL: thumb,
                sourceKind: .youtubeMusic,
                sourceID: item.videoId
            )
        }
        return SearchResults(tracks: tracks)
    }

    private func resolveInvidiousStream(baseURL: URL, videoID: String, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let url = baseURL.appendingPathComponent("api/v1/videos/\(videoID)")
        let data = try await performGET(url: url)
        let response = try JSONDecoder().decode(InvidiousVideoResponse.self, from: data)

        let audioOnly = response.adaptiveFormats
            .filter { ($0.type ?? "").lowercased().hasPrefix("audio/") }
            .map { format in
                PipedAudioStream(
                    url: format.url,
                    format: nil,
                    quality: nil,
                    mimeType: format.type,
                    codec: format.type,
                    bitrate: format.bitrate.flatMap(Int.init)
                )
            }

        guard let chosen = Self.selectBestAudioStream(from: audioOnly, preferredQuality: preferredQuality),
              let streamURL = URL(string: chosen.url) else {
            throw PluginError.streamNotFound(trackTitle: videoID)
        }

        let bitrateKbps = chosen.bitrate.map { $0 >= 1000 ? $0 / 1000 : $0 }
        let codec = Self.normalizedCodec(codec: chosen.codec, mimeType: chosen.mimeType)
        return StreamDescriptor(
            url: streamURL,
            codec: codec,
            bitrateKbps: bitrateKbps,
            isLossless: false,
            sourceKind: .youtubeMusic,
            expiresAt: Date().addingTimeInterval(4 * 3600),
            mimeType: chosen.mimeType
        )
    }

    // MARK: - Helpers

    private func isLikelyInvidious(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        return host.contains("invidious") || host.hasPrefix("inv.") || host.contains("yewtu")
    }

    private func performGET(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = perRequestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw PluginError.httpError(statusCode: -1, url: url)
        }
        guard (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: http.statusCode, url: url)
        }
        return data
    }

    static func selectBestAudioStream(
        from streams: [PipedAudioStream],
        preferredQuality: MediaQualityTier
    ) -> PipedAudioStream? {
        guard !streams.isEmpty else { return nil }
        let sorted = streams.sorted { lhs, rhs in
            let lBitrate = (lhs.bitrate ?? 0) >= 1000 ? (lhs.bitrate ?? 0) / 1000 : (lhs.bitrate ?? 0)
            let rBitrate = (rhs.bitrate ?? 0) >= 1000 ? (rhs.bitrate ?? 0) / 1000 : (rhs.bitrate ?? 0)
            return lBitrate < rBitrate
        }
        guard let cap = preferredQuality.maxBitrateKbps else {
            return sorted.last
        }
        let underCap = sorted.filter { stream in
            let kbps = (stream.bitrate ?? 0) >= 1000 ? (stream.bitrate ?? 0) / 1000 : (stream.bitrate ?? 0)
            return kbps <= cap
        }
        return underCap.last ?? sorted.first
    }

    static func extractVideoID(from rawURL: String?) -> String? {
        guard let rawURL else { return nil }
        if let components = URLComponents(string: rawURL),
           let v = components.queryItems?.first(where: { $0.name == "v" })?.value,
           !v.isEmpty {
            return v
        }
        if rawURL.hasPrefix("/watch?v=") {
            return String(rawURL.dropFirst("/watch?v=".count)).components(separatedBy: "&").first
        }
        if !rawURL.contains("/") && rawURL.count >= 6 {
            return rawURL
        }
        return nil
    }

    static func normalizedCodec(codec: String?, mimeType: String?) -> String {
        let combined = "\(codec ?? "") \(mimeType ?? "")".lowercased()
        if combined.contains("opus") || combined.contains("webm") {
            return "opus"
        }
        if combined.contains("mp4a") || combined.contains("aac") || combined.contains("m4a") || combined.contains("mp4") {
            return "aac"
        }
        if combined.contains("flac") {
            return "flac"
        }
        return "audio"
    }
}

// MARK: - Wire Models

struct PipedSearchResponse: Decodable {
    let items: [PipedSearchItem]
}

struct PipedSearchItem: Decodable {
    let url: String?
    let title: String?
    let thumbnail: String?
    let uploaderName: String?
    let duration: Int?
}

struct PipedStreamsResponse: Decodable {
    let audioStreams: [PipedAudioStream]
    let relatedStreams: [PipedSearchItem]?
}

struct PipedAudioStream: Decodable {
    let url: String
    let format: String?
    let quality: String?
    let mimeType: String?
    let codec: String?
    let bitrate: Int?
}

struct InvidiousSearchItem: Decodable {
    let videoId: String
    let title: String
    let author: String?
    let lengthSeconds: Int?
    let videoThumbnails: [InvidiousThumbnail]?
}

struct InvidiousThumbnail: Decodable {
    let url: String?
}

struct InvidiousVideoResponse: Decodable {
    let adaptiveFormats: [InvidiousAdaptiveFormat]
}

struct InvidiousAdaptiveFormat: Decodable {
    let url: String
    let type: String?
    let bitrate: String?
}
