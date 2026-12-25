import Foundation
import AshkanplayerCore

public final class InternetArchivePlugin: AudioSourcePlugin, @unchecked Sendable {
    public let id = "internet-archive"
    public let name = "Internet Archive"
    public let sourceKind: AudioSourceKind = .internetArchive
    public let priority: Int = 30
    public let supportedQualities: [MediaQualityTier] = [.normal, .high, .veryHigh, .lossless]

    private let baseURL: URL
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: "https://archive.org")!,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    public func search(query: String) async throws -> SearchResults {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return SearchResults() }

        let escaped = trimmed.replacingOccurrences(of: "\"", with: "")
        var components = URLComponents(url: baseURL.appendingPathComponent("advancedsearch.php"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: "(\(escaped)) AND mediatype:audio"),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "year"),
            URLQueryItem(name: "rows", value: "12"),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "output", value: "json")
        ]
        guard let url = components?.url else { throw PluginError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: url)
        }

        let decoded = try JSONDecoder().decode(ArchiveSearchResponse.self, from: data)
        let tracks = decoded.response.docs.compactMap { doc -> Track? in
            guard let id = doc.identifier, let title = doc.title else { return nil }
            let artist = doc.creator?.displayValue ?? "Internet Archive"
            let artwork = baseURL.appendingPathComponent("services/img/\(id)")
            return Track(
                id: "archive:\(id)",
                title: title,
                artist: artist,
                duration: 0,
                artworkURL: artwork,
                sourceKind: .internetArchive,
                sourceID: id,
                releaseYear: doc.year.flatMap(Int.init),
                isFLACAvailable: true
            )
        }
        return SearchResults(tracks: tracks)
    }

    public func resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor {
        let metaURL = baseURL.appendingPathComponent("metadata/\(track.sourceID)")
        let (data, response) = try await session.data(from: metaURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PluginError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, url: metaURL)
        }

        let metadata = try JSONDecoder().decode(ArchiveMetadataResponse.self, from: data)
        let files = metadata.files ?? []

        let flacFiles = files.filter { $0.name.lowercased().hasSuffix(".flac") }
        let mp3Files = files.filter { $0.name.lowercased().hasSuffix(".mp3") }

        let selected: (file: ArchiveFile, isFLAC: Bool)
        if preferredQuality == .lossless, let flac = flacFiles.first {
            selected = (flac, true)
        } else if let mp3 = mp3Files.first {
            selected = (mp3, false)
        } else if let flac = flacFiles.first {
            selected = (flac, true)
        } else {
            throw PluginError.streamNotFound(trackTitle: track.title)
        }

        let encodedName = selected.file.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? selected.file.name
        guard let downloadURL = URL(string: "\(baseURL.absoluteString)/download/\(track.sourceID)/\(encodedName)") else {
            throw PluginError.invalidURL
        }

        return StreamDescriptor(
            url: downloadURL,
            codec: selected.isFLAC ? "FLAC" : "MP3",
            bitrateKbps: selected.isFLAC ? nil : 192,
            isLossless: selected.isFLAC,
            sourceKind: .internetArchive,
            mimeType: selected.isFLAC ? "audio/flac" : "audio/mpeg"
        )
    }
}

struct ArchiveSearchResponse: Decodable {
    let response: ArchiveSearchBody
}

struct ArchiveSearchBody: Decodable {
    let docs: [ArchiveDoc]
}

struct ArchiveDoc: Decodable {
    let identifier: String?
    let title: String?
    let creator: StringOrArray?
    let year: String?
}

struct StringOrArray: Decodable {
    let displayValue: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode(String.self) {
            displayValue = single
        } else if let list = try? container.decode([String].self) {
            displayValue = list.joined(separator: ", ")
        } else {
            displayValue = "Unknown"
        }
    }
}

struct ArchiveMetadataResponse: Decodable {
    let files: [ArchiveFile]?
}

struct ArchiveFile: Decodable {
    let name: String
    let format: String?
    let length: String?
}
