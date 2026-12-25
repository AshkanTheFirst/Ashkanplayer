import Foundation
import AshkanplayerCore

public actor PluginRegistry {
    public let pipedPlugin: PipedInvidiousPlugin
    public let jamendoPlugin: JamendoPlugin
    public let archivePlugin: InternetArchivePlugin
    public let soundCloudPlugin: SoundCloudPublicPlugin
    public let musicBrainzPlugin: MusicBrainzPlugin
    public let iTunesPlugin: iTunesSearchPlugin

    private var customResolverEndpoint: URL?
    private let session: URLSession
    private var plugins: [any AudioSourcePlugin]

    public init(
        pipedPlugin: PipedInvidiousPlugin = PipedInvidiousPlugin(),
        jamendoPlugin: JamendoPlugin = JamendoPlugin(),
        archivePlugin: InternetArchivePlugin = InternetArchivePlugin(),
        soundCloudPlugin: SoundCloudPublicPlugin = SoundCloudPublicPlugin(),
        musicBrainzPlugin: MusicBrainzPlugin = MusicBrainzPlugin(),
        iTunesPlugin: iTunesSearchPlugin = iTunesSearchPlugin(),
        session: URLSession = .shared
    ) {
        self.pipedPlugin = pipedPlugin
        self.jamendoPlugin = jamendoPlugin
        self.archivePlugin = archivePlugin
        self.soundCloudPlugin = soundCloudPlugin
        self.musicBrainzPlugin = musicBrainzPlugin
        self.iTunesPlugin = iTunesPlugin
        self.session = session
        self.plugins = [pipedPlugin, jamendoPlugin, archivePlugin, soundCloudPlugin]
            .sorted(by: { $0.priority < $1.priority })
    }

    public func updatePipedInstances(_ urls: [URL]) {
        pipedPlugin.updateInstances(urls)
    }

    public func setCustomResolverEndpoint(_ url: URL?) {
        customResolverEndpoint = url
    }

    public func getCustomResolverEndpoint() -> URL? {
        customResolverEndpoint
    }

    public func searchAll(query: String, filter: AudioSourceKind? = nil) async -> SearchResults {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return SearchResults() }

        let targets = plugins.filter { filter == nil || $0.sourceKind == filter }

        var combinedTracks: [Track] = []
        var combinedAlbums: [Album] = []
        var combinedArtists: [Artist] = []

        await withTaskGroup(of: SearchResults?.self) { group in
            for plugin in targets {
                group.addTask {
                    try? await plugin.search(query: trimmed)
                }
            }
            for await result in group {
                guard let result else { continue }
                combinedTracks.append(contentsOf: result.tracks)
                combinedAlbums.append(contentsOf: result.albums)
                combinedArtists.append(contentsOf: result.artists)
            }
        }

        // Preserve source badges and deduplicate identical IDs only.
        var seenIDs = Set<String>()
        let uniqueTracks = combinedTracks.filter { track in
            seenIDs.insert(track.id).inserted
        }
        return SearchResults(tracks: uniqueTracks, albums: combinedAlbums, artists: combinedArtists)
    }

    public func resolveBestStream(
        for track: Track,
        preferredQuality: MediaQualityTier
    ) async throws -> StreamDescriptor {
        // Explicit offline download always wins.
        if let localURL = track.localFileURL, FileManager.default.fileExists(atPath: localURL.path) {
            let ext = localURL.pathExtension.uppercased()
            let isLossless = ["FLAC", "ALAC", "WAV", "AIFF"].contains(ext)
            return StreamDescriptor(
                url: localURL,
                codec: ext.isEmpty ? "LOCAL" : ext,
                isLossless: isLossless,
                sourceKind: .localOffline
            )
        }

        // Strict cross-source FLAC upgrade check when user prefers lossless and track is on a lossy source.
        if preferredQuality == .lossless && !track.sourceKind.supportsLossless {
            if let upgraded = await attemptStrictFLACUpgrade(for: track) {
                return upgraded
            }
        }

        // Optional custom resolver endpoint slot.
        if let customURL = customResolverEndpoint,
           let customStream = try? await resolveViaCustomEndpoint(endpoint: customURL, track: track, preferredQuality: preferredQuality) {
            return customStream
        }

        // Resolve via the track's pinned primary source.
        if let pinned = plugins.first(where: { $0.sourceKind == track.sourceKind }) {
            do {
                return try await pinned.resolveStream(for: track, preferredQuality: preferredQuality)
            } catch {
                // If track originated from iTunes metadata placeholder, search Piped by artist+title.
                if track.id.hasPrefix("itunes:") {
                    return try await searchAndResolveOnPiped(track: track, preferredQuality: preferredQuality)
                }
                throw error
            }
        }

        throw PluginError.unsupportedSource(track.sourceKind)
    }

    // MARK: - Strict FLAC Upgrade Matching

    public static func isStrictMetadataMatch(target: Track, candidate: Track, toleranceSeconds: TimeInterval = 3.0) -> Bool {
        if let tISRC = target.isrc?.trimmingCharacters(in: .whitespacesAndNewlines), !tISRC.isEmpty,
           let cISRC = candidate.isrc?.trimmingCharacters(in: .whitespacesAndNewlines), !cISRC.isEmpty {
            return tISRC.caseInsensitiveCompare(cISRC) == .orderedSame
        }

        let normTargetTitle = TextNormalizer.normalize(target.title)
        let normCandidateTitle = TextNormalizer.normalize(candidate.title)
        let normTargetArtist = TextNormalizer.normalize(TextNormalizer.primaryArtist(target.artist))
        let normCandidateArtist = TextNormalizer.normalize(TextNormalizer.primaryArtist(candidate.artist))

        guard !normTargetTitle.isEmpty,
              !normTargetArtist.isEmpty,
              normTargetTitle == normCandidateTitle,
              normTargetArtist == normCandidateArtist else {
            return false
        }

        guard target.duration > 0, candidate.duration > 0 else {
            return false
        }
        return abs(target.duration - candidate.duration) <= toleranceSeconds
    }

    private func attemptStrictFLACUpgrade(for track: Track) async -> StreamDescriptor? {
        let query = "\(track.artist) \(track.title)"
        let losslessPlugins: [any AudioSourcePlugin] = [jamendoPlugin, archivePlugin]

        for plugin in losslessPlugins {
            guard let searchResults = try? await plugin.search(query: query) else { continue }
            guard let match = searchResults.tracks.first(where: { Self.isStrictMetadataMatch(target: track, candidate: $0) }) else {
                continue
            }
            if let stream = try? await plugin.resolveStream(for: match, preferredQuality: .lossless), stream.isLossless {
                return stream
            }
        }
        return nil
    }

    private func searchAndResolveOnPiped(track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let results = try await pipedPlugin.search(query: "\(track.artist) \(track.title)")
        guard let best = results.tracks.first else {
            throw PluginError.streamNotFound(trackTitle: track.title)
        }
        return try await pipedPlugin.resolveStream(for: best, preferredQuality: preferredQuality)
    }

    private func resolveViaCustomEndpoint(
        endpoint: URL,
        track: Track,
        preferredQuality: MediaQualityTier
    ) async throws -> StreamDescriptor {
        var components = URLComponents(url: endpoint.appendingPathComponent("resolve"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "title", value: track.title),
            URLQueryItem(name: "artist", value: track.artist),
            URLQueryItem(name: "quality", value: preferredQuality.rawValue)
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }
        struct CustomResponse: Decodable {
            let url: String
            let codec: String?
            let bitrateKbps: Int?
            let isLossless: Bool?
        }
        let decoded = try JSONDecoder().decode(CustomResponse.self, from: data)
        guard let streamURL = URL(string: decoded.url) else { throw PluginError.invalidURL }
        return StreamDescriptor(
            url: streamURL,
            codec: decoded.codec ?? "AUDIO",
            bitrateKbps: decoded.bitrateKbps,
            isLossless: decoded.isLossless ?? false,
            sourceKind: .custom
        )
    }
}
