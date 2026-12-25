import Foundation
import AshkanplayerCore

public enum PluginError: Error, LocalizedError, Sendable {
    case invalidURL
    case httpError(statusCode: Int, url: URL?)
    case decodingFailed(String)
    case allInstancesFailed(lastError: String)
    case streamNotFound(trackTitle: String)
    case unsupportedSource(AudioSourceKind)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid plugin URL."
        case .httpError(let code, let url):
            return "HTTP \(code) from \(url?.host ?? "server")."
        case .decodingFailed(let detail):
            return "Failed to parse plugin response: \(detail)"
        case .allInstancesFailed(let last):
            return "All configured instances failed. Last error: \(last)"
        case .streamNotFound(let title):
            return "No playable stream found for \"\(title)\"."
        case .unsupportedSource(let source):
            return "Source \(source.displayName) is not supported."
        }
    }
}

public protocol MetadataProvider: Sendable {
    var sourceKind: AudioSourceKind { get }
    func search(query: String, filter: AudioSourceKind?) async throws -> SearchResults
}

public protocol AudioSourcePlugin: Sendable {
    var id: String { get }
    var name: String { get }
    var sourceKind: AudioSourceKind { get }
    var priority: Int { get }
    var supportedQualities: [MediaQualityTier] { get }

    func search(query: String) async throws -> SearchResults
    func resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor
}

public protocol LyricsPlugin: Sendable {
    var id: String { get }
    func fetchLyrics(title: String, artist: String, album: String?, duration: TimeInterval?) async throws -> LyricDocument?
}

public protocol RecommendationPlugin: Sendable {
    var id: String { get }
    func fetchTrending(limit: Int) async throws -> [Track]
    func fetchSimilarTracks(seed: Track, limit: Int) async throws -> [Track]
}

public struct InstanceHealthResult: Identifiable, Sendable {
    public var id: String { baseURL.absoluteString }
    public let baseURL: URL
    public let isHealthy: Bool
    public let latencyMs: Int?
    public let errorMessage: String?

    public init(baseURL: URL, isHealthy: Bool, latencyMs: Int?, errorMessage: String?) {
        self.baseURL = baseURL
        self.isHealthy = isHealthy
        self.latencyMs = latencyMs
        self.errorMessage = errorMessage
    }
}
