import Foundation
import AshkanplayerCore

public actor StreamResolverCache {
    private struct CacheKey: Hashable {
        let trackID: String
        let quality: MediaQualityTier
    }

    private struct Entry {
        let descriptor: StreamDescriptor
        let storedAt: Date
    }

    private var entries: [CacheKey: Entry] = [:]
    private let defaultTTL: TimeInterval

    public init(defaultTTL: TimeInterval = 3600) {
        self.defaultTTL = defaultTTL
    }

    public func cachedStream(for trackID: String, quality: MediaQualityTier, now: Date = Date()) -> StreamDescriptor? {
        let key = CacheKey(trackID: trackID, quality: quality)
        guard let entry = entries[key] else { return nil }

        if let expiresAt = entry.descriptor.expiresAt, now >= expiresAt {
            entries.removeValue(forKey: key)
            return nil
        }
        if now.timeIntervalSince(entry.storedAt) >= defaultTTL {
            entries.removeValue(forKey: key)
            return nil
        }
        return entry.descriptor
    }

    public func store(_ descriptor: StreamDescriptor, for trackID: String, quality: MediaQualityTier, now: Date = Date()) {
        let key = CacheKey(trackID: trackID, quality: quality)
        entries[key] = Entry(descriptor: descriptor, storedAt: now)
    }

    public func invalidate(trackID: String) {
        entries = entries.filter { $0.key.trackID != trackID }
    }

    public func clearAll() {
        entries.removeAll()
    }
}
