import Foundation
import AshkanplayerCore

public struct ImportedSpotifyEntry: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let spotifyURI: String?
    public let title: String
    public let artist: String
    public let album: String?
    public let durationSeconds: TimeInterval?
    public let isrc: String?

    public init(
        id: String = UUID().uuidString,
        spotifyURI: String? = nil,
        title: String,
        artist: String,
        album: String? = nil,
        durationSeconds: TimeInterval? = nil,
        isrc: String? = nil
    ) {
        self.id = id
        self.spotifyURI = spotifyURI
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSeconds = durationSeconds
        self.isrc = isrc
    }
}

public struct PublicPlaylistImportResult: Sendable {
    public let name: String
    public let entries: [ImportedSpotifyEntry]
    public let isTruncatedAt100Cap: Bool

    public init(name: String, entries: [ImportedSpotifyEntry], isTruncatedAt100Cap: Bool) {
        self.name = name
        self.entries = entries
        self.isTruncatedAt100Cap = isTruncatedAt100Cap
    }
}

public enum SpotifyImportError: Error, LocalizedError, Sendable {
    case emptyInput
    case invalidCSV
    case invalidJSON(String)
    case invalidPlaylistURL
    case unexpectedEmbedFormat

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "The imported file or input was empty."
        case .invalidCSV:
            return "Could not parse Spotify CSV columns."
        case .invalidJSON(let detail):
            return "Could not parse Spotify JSON export: \(detail)"
        case .invalidPlaylistURL:
            return "Please enter a valid open.spotify.com/playlist/ URL."
        case .unexpectedEmbedFormat:
            return "Could not extract playlist tracks from the public Spotify page. Use Exportify CSV or JSON export instead."
        }
    }
}

public enum SpotifyExportParser {
    /// RFC-4180 compliant parser for Exportify CSV exports (supports quoted commas, escaped quotes, and newlines).
    public static func parseExportifyCSV(_ csv: String) throws -> [ImportedSpotifyEntry] {
        let stripped = csv.hasPrefix("\u{FEFF}") ? String(csv.dropFirst()) : csv
        let rows = parseCSVRows(stripped)
        guard let header = rows.first, !header.isEmpty else {
            throw SpotifyImportError.emptyInput
        }

        let normalizedHeaders = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func index(matching candidates: [String]) -> Int? {
            for candidate in candidates {
                if let idx = normalizedHeaders.firstIndex(where: { $0 == candidate || $0.contains(candidate) }) {
                    return idx
                }
            }
            return nil
        }

        guard let titleIdx = index(matching: ["track name", "title", "track"]) else {
            throw SpotifyImportError.invalidCSV
        }
        let artistIdx = index(matching: ["artist name(s)", "artist name", "artist"])
        let albumIdx = index(matching: ["album name", "album"])
        let uriIdx = index(matching: ["track uri", "uri"])
        let durationIdx = index(matching: ["duration (ms)", "duration_ms", "duration"])
        let isrcIdx = index(matching: ["isrc"])

        var entries: [ImportedSpotifyEntry] = []
        for row in rows.dropFirst() {
            guard titleIdx < row.count else { continue }
            let title = row[titleIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            let artist = artistIdx.flatMap { $0 < row.count ? row[$0] : nil }?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown Artist"
            let album = albumIdx.flatMap { $0 < row.count ? row[$0] : nil }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let uri = uriIdx.flatMap { $0 < row.count ? row[$0] : nil }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let isrc = isrcIdx.flatMap { $0 < row.count ? row[$0] : nil }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let durationRaw = durationIdx.flatMap { $0 < row.count ? row[$0] : nil }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let durationSeconds = durationRaw.flatMap(Double.init).map { $0 > 1000 ? $0 / 1000.0 : $0 }

            entries.append(ImportedSpotifyEntry(
                spotifyURI: (uri?.isEmpty == false) ? uri : nil,
                title: title,
                artist: artist.isEmpty ? "Unknown Artist" : artist,
                album: (album?.isEmpty == false) ? album : nil,
                durationSeconds: durationSeconds,
                isrc: (isrc?.isEmpty == false) ? isrc : nil
            ))
        }
        return entries
    }

    /// Parses Spotify's official GDPR `YourLibrary.json` file.
    public static func parseYourLibraryJSON(_ data: Data) throws -> [ImportedSpotifyEntry] {
        struct LibraryFile: Decodable {
            struct LibraryTrack: Decodable {
                let artist: String?
                let album: String?
                let track: String?
                let uri: String?
            }
            let tracks: [LibraryTrack]?
        }

        do {
            let decoded = try JSONDecoder().decode(LibraryFile.self, from: data)
            return (decoded.tracks ?? []).compactMap { item in
                guard let title = item.track?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
                    return nil
                }
                return ImportedSpotifyEntry(
                    spotifyURI: item.uri,
                    title: title,
                    artist: item.artist ?? "Unknown Artist",
                    album: item.album
                )
            }
        } catch {
            throw SpotifyImportError.invalidJSON(error.localizedDescription)
        }
    }

    /// Parses Spotify's official `Playlist1.json` export file.
    public static func parsePlaylistJSON(_ data: Data) throws -> [(name: String, tracks: [ImportedSpotifyEntry])] {
        struct PlaylistExportFile: Decodable {
            struct ExportPlaylist: Decodable {
                struct ItemWrapper: Decodable {
                    struct TrackDetail: Decodable {
                        let trackName: String?
                        let artistName: String?
                        let albumName: String?
                        let trackUri: String?
                    }
                    let track: TrackDetail?
                }
                let name: String?
                let items: [ItemWrapper]?
            }
            let playlists: [ExportPlaylist]?
        }

        do {
            let decoded = try JSONDecoder().decode(PlaylistExportFile.self, from: data)
            return (decoded.playlists ?? []).map { playlist in
                let entries: [ImportedSpotifyEntry] = (playlist.items ?? []).compactMap { wrapper in
                    guard let t = wrapper.track,
                          let title = t.trackName?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !title.isEmpty else { return nil }
                    return ImportedSpotifyEntry(
                        spotifyURI: t.trackUri,
                        title: title,
                        artist: t.artistName ?? "Unknown Artist",
                        album: t.albumName
                    )
                }
                return (name: playlist.name ?? "Imported Playlist", tracks: entries)
            }
        } catch {
            throw SpotifyImportError.invalidJSON(error.localizedDescription)
        }
    }

    public static func extractPlaylistID(from urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "/playlist/") {
            let suffix = trimmed[range.upperBound...]
            let id = suffix.split(whereSeparator: { $0 == "?" || $0 == "/" || $0 == "#" }).first
            return id.map(String.init)
        }
        if trimmed.hasPrefix("spotify:playlist:") {
            return String(trimmed.dropFirst("spotify:playlist:".count))
        }
        return nil
    }

    /// Best-effort parser for Spotify's public embed page (`__NEXT_DATA__` JSON).
    /// Flags `isTruncatedAt100Cap` whenever 100 or more tracks are returned.
    public static func parsePublicEmbedHTML(_ html: String) throws -> PublicPlaylistImportResult {
        guard let marker = html.range(of: #"id="__NEXT_DATA__"[^>]*>"#, options: .regularExpression),
              let endRange = html.range(of: "</script>", range: marker.upperBound..<html.endIndex) else {
            throw SpotifyImportError.unexpectedEmbedFormat
        }
        let jsonString = String(html[marker.upperBound..<endRange.lowerBound])
        guard let jsonData = jsonString.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let props = root["props"] as? [String: Any],
              let pageProps = props["pageProps"] as? [String: Any],
              let state = pageProps["state"] as? [String: Any],
              let dataDict = state["data"] as? [String: Any],
              let entity = dataDict["entity"] as? [String: Any] else {
            throw SpotifyImportError.unexpectedEmbedFormat
        }

        let name = (entity["name"] as? String) ?? (entity["title"] as? String) ?? "Spotify Playlist"
        let trackList = (entity["trackList"] as? [[String: Any]]) ?? []
        let entries: [ImportedSpotifyEntry] = trackList.compactMap { item in
            guard let title = item["title"] as? String, !title.isEmpty else { return nil }
            let artist = (item["subtitle"] as? String) ?? "Unknown Artist"
            let uri = item["uri"] as? String
            let durationMs = item["duration"] as? Double
            return ImportedSpotifyEntry(
                spotifyURI: uri,
                title: title,
                artist: artist,
                durationSeconds: durationMs.map { $0 / 1000.0 }
            )
        }
        return PublicPlaylistImportResult(
            name: name,
            entries: entries,
            isTruncatedAt100Cap: entries.count >= 100
        )
    }

    public static func fetchPublicPlaylist(
        urlString: String,
        session: URLSession = .shared
    ) async throws -> PublicPlaylistImportResult {
        guard let playlistID = extractPlaylistID(from: urlString),
              let embedURL = URL(string: "https://open.spotify.com/embed/playlist/\(playlistID)") else {
            throw SpotifyImportError.invalidPlaylistURL
        }
        var request = URLRequest(url: embedURL)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: request)
        guard let html = String(data: data, encoding: .utf8) else {
            throw SpotifyImportError.unexpectedEmbedFormat
        }
        return try parsePublicEmbedHTML(html)
    }

    // MARK: - RFC-4180 CSV State Machine

    static func parseCSVRows(_ input: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        let chars = Array(input)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == "," {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r" {
                    if i + 1 < chars.count && chars[i + 1] == "\n" {
                        i += 1
                    }
                    currentRow.append(currentField)
                    if currentRow.contains(where: { !$0.isEmpty }) {
                        rows.append(currentRow)
                    }
                    currentRow = []
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField)
                    if currentRow.contains(where: { !$0.isEmpty }) {
                        rows.append(currentRow)
                    }
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            if currentRow.contains(where: { !$0.isEmpty }) {
                rows.append(currentRow)
            }
        }
        return rows
    }
}
