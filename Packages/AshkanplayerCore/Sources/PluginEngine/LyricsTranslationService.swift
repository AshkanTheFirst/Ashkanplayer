import Foundation
import AshkanplayerCore

#if canImport(Translation)
import Translation
#endif

/// Handles in-place, offline/on-device lyric translation via Apple's iOS 18+ `TranslationSession`.
/// Because `TranslationSession` is provided by SwiftUI's `.translationTask(_:action:)` modifier,
/// callers pass the active session into `translate(document:targetLanguage:using:)`.
public actor LyricsTranslationService {
    private var cache: [String: [String]] = [:]

    public init() {}

    public func cachedTranslation(documentID: String, targetLanguage: String) -> [String]? {
        cache["\(documentID)::\(targetLanguage)"]
    }

    public func storeTranslation(_ lines: [String], documentID: String, targetLanguage: String) {
        cache["\(documentID)::\(targetLanguage)"] = lines
    }

    #if canImport(Translation)
    @available(iOS 18.0, macOS 15.0, *)
    public func translate(
        document: LyricDocument,
        targetLanguage: String,
        using session: TranslationSession
    ) async throws -> [String] {
        let key = "\(document.id)::\(targetLanguage)"
        if let existing = cache[key] {
            return existing
        }

        let requests = document.lines.enumerated().map { index, line in
            TranslationSession.Request(sourceText: line.text, clientIdentifier: "\(index)")
        }
        guard !requests.isEmpty else { return [] }

        let responses = try await session.translations(from: requests)
        var results = document.lines.map(\.text)
        for response in responses {
            if let idString = response.clientIdentifier,
               let index = Int(idString),
               results.indices.contains(index) {
                results[index] = response.targetText
            }
        }
        cache[key] = results
        return results
    }
    #endif
}
