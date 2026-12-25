import Foundation

public enum CacheCategory: String, CaseIterable, Codable, Sendable {
    case audioStream = "audio_streams"
    case artwork = "artwork"
    case lyrics = "lyrics"
}

public struct CacheBreakdown: Codable, Equatable, Sendable {
    public let audioStreamBytes: Int64
    public let artworkBytes: Int64
    public let lyricsBytes: Int64
    public let offlineDownloadsBytes: Int64

    public init(
        audioStreamBytes: Int64,
        artworkBytes: Int64,
        lyricsBytes: Int64,
        offlineDownloadsBytes: Int64
    ) {
        self.audioStreamBytes = audioStreamBytes
        self.artworkBytes = artworkBytes
        self.lyricsBytes = lyricsBytes
        self.offlineDownloadsBytes = offlineDownloadsBytes
    }

    public var temporaryCacheBytes: Int64 {
        audioStreamBytes + artworkBytes + lyricsBytes
    }

    public var totalBytes: Int64 {
        temporaryCacheBytes + offlineDownloadsBytes
    }

    public static func formattedBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

public final class StorageCacheManager: @unchecked Sendable {
    public let baseCacheURL: URL
    public let offlineDownloadsURL: URL
    public var maxCacheBytes: Int64

    private let fileManager: FileManager
    private let lock = NSLock()

    public init(
        baseCacheURL: URL = StorageCacheManager.defaultBaseCacheURL(),
        offlineDownloadsURL: URL = StorageCacheManager.defaultOfflineDownloadsURL(),
        maxCacheBytes: Int64 = 1_073_741_824,
        fileManager: FileManager = .default
    ) {
        self.baseCacheURL = baseCacheURL
        self.offlineDownloadsURL = offlineDownloadsURL
        self.maxCacheBytes = maxCacheBytes
        self.fileManager = fileManager
        ensureDirectoriesExist()
    }

    public static func defaultBaseCacheURL() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent("Ashkanplayer", isDirectory: true)
    }

    public static func defaultOfflineDownloadsURL() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return documents.appendingPathComponent("OfflineAudio", isDirectory: true)
    }

    public func directoryURL(for category: CacheCategory) -> URL {
        baseCacheURL.appendingPathComponent(category.rawValue, isDirectory: true)
    }

    public func cacheFileURL(category: CacheCategory, key: String) -> URL {
        directoryURL(for: category).appendingPathComponent(sanitizedFilename(key))
    }

    public func offlineFileURL(filename: String) -> URL {
        offlineDownloadsURL.appendingPathComponent(sanitizedFilename(filename))
    }

    @discardableResult
    public func writeCacheFile(category: CacheCategory, key: String, data: Data) throws -> URL {
        ensureDirectoriesExist()
        let url = cacheFileURL(category: category, key: key)
        try data.write(to: url, options: .atomic)
        try enforceLRUCacheLimitIfNeeded(activeProtectedURLs: [])
        return url
    }

    public func readCacheFile(category: CacheCategory, key: String) -> Data? {
        let url = cacheFileURL(category: category, key: key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return try? Data(contentsOf: url)
    }

    @discardableResult
    public func writeOfflineDownload(filename: String, data: Data) throws -> URL {
        ensureDirectoriesExist()
        let url = offlineFileURL(filename: filename)
        try data.write(to: url, options: .atomic)
        return url
    }

    public func offlineDownloadExists(filename: String) -> Bool {
        fileManager.fileExists(atPath: offlineFileURL(filename: filename).path)
    }

    public func computeBreakdown() async -> CacheBreakdown {
        lock.withLock {
            CacheBreakdown(
                audioStreamBytes: directorySize(at: directoryURL(for: .audioStream)),
                artworkBytes: directorySize(at: directoryURL(for: .artwork)),
                lyricsBytes: directorySize(at: directoryURL(for: .lyrics)),
                offlineDownloadsBytes: directorySize(at: offlineDownloadsURL)
            )
        }
    }

    /// Removes temporary stream, artwork, and lyrics caches while leaving `offlineDownloadsURL`
    /// and any actively playing URLs in `activeProtectedURLs` completely untouched.
    public func clearTemporaryCaches(activeProtectedURLs: Set<URL> = []) async throws {
        let protectedPaths = Set(activeProtectedURLs.map { $0.standardizedFileURL.path })
        try lock.withLock {
            for category in CacheCategory.allCases {
                let dir = directoryURL(for: category)
                try removeFiles(in: dir, protectedPaths: protectedPaths)
            }
        }
    }

    /// Explicitly removes downloaded offline tracks in `offlineDownloadsURL` only.
    public func deleteAllOfflineDownloads(activeProtectedURLs: Set<URL> = []) async throws {
        let protectedPaths = Set(activeProtectedURLs.map { $0.standardizedFileURL.path })
        try lock.withLock {
            try removeFiles(in: offlineDownloadsURL, protectedPaths: protectedPaths)
        }
    }

    public func deleteOfflineDownload(filename: String, activeProtectedURLs: Set<URL> = []) throws {
        let url = offlineFileURL(filename: filename).standardizedFileURL
        let protectedPaths = Set(activeProtectedURLs.map { $0.standardizedFileURL.path })
        guard !protectedPaths.contains(url.path) else { return }
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    public func enforceLRUCacheLimitIfNeeded(activeProtectedURLs: Set<URL>) throws {
        guard maxCacheBytes > 0 else { return }
        let protectedPaths = Set(activeProtectedURLs.map { $0.standardizedFileURL.path })

        try lock.withLock {
            var entries: [(url: URL, size: Int64, modified: Date)] = []
            var totalSize: Int64 = 0

            for category in CacheCategory.allCases {
                let dir = directoryURL(for: category)
                let files = enumeratedFiles(in: dir)
                for file in files {
                    let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
                    guard values?.isRegularFile == true else { continue }
                    let size = Int64(values?.fileSize ?? 0)
                    let modified = values?.contentModificationDate ?? .distantPast
                    entries.append((file, size, modified))
                    totalSize += size
                }
            }

            guard totalSize > maxCacheBytes else { return }
            entries.sort(by: { $0.modified < $1.modified })

            for entry in entries {
                if totalSize <= maxCacheBytes { break }
                if protectedPaths.contains(entry.url.standardizedFileURL.path) { continue }
                try? fileManager.removeItem(at: entry.url)
                totalSize -= entry.size
            }
        }
    }

    // MARK: - Private helpers

    private func ensureDirectoriesExist() {
        lock.withLock {
            for category in CacheCategory.allCases {
                try? fileManager.createDirectory(at: directoryURL(for: category), withIntermediateDirectories: true)
            }
            try? fileManager.createDirectory(at: offlineDownloadsURL, withIntermediateDirectories: true)
        }
    }

    private func directorySize(at url: URL) -> Int64 {
        var total: Int64 = 0
        for file in enumeratedFiles(in: url) {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }

    private func enumeratedFiles(in directory: URL) -> [URL] {
        guard fileManager.fileExists(atPath: directory.path),
              let enumerator = fileManager.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }
        var result: [URL] = []
        for case let fileURL as URL in enumerator {
            result.append(fileURL)
        }
        return result
    }

    private func removeFiles(in directory: URL, protectedPaths: Set<String>) throws {
        for file in enumeratedFiles(in: directory) {
            let values = try? file.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            if protectedPaths.contains(file.standardizedFileURL.path) { continue }
            try fileManager.removeItem(at: file)
        }
    }

    private func sanitizedFilename(_ raw: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let cleaned = raw.components(separatedBy: invalid).joined(separator: "_")
        return cleaned.isEmpty ? UUID().uuidString : cleaned
    }
}
