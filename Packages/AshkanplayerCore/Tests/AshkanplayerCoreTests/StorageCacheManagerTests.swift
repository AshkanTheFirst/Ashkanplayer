import XCTest
@testable import AshkanplayerCore

final class StorageCacheManagerTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("AshkanplayerTests-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempRoot)
        super.tearDown()
    }

    func testClearTemporaryCachesPreservesOfflineDownloadsAndProtectedURLs() async throws {
        let manager = StorageCacheManager(
            baseCacheURL: tempRoot.appendingPathComponent("Caches"),
            offlineDownloadsURL: tempRoot.appendingPathComponent("Offline")
        )
        let streamURL = try manager.writeCacheFile(category: .audioStream, key: "s1.opus", data: Data(repeating: 1, count: 1024))
        let activeURL = try manager.writeCacheFile(category: .audioStream, key: "active.opus", data: Data(repeating: 2, count: 512))
        let artworkURL = try manager.writeCacheFile(category: .artwork, key: "art1.jpg", data: Data(repeating: 3, count: 256))
        let lyricsURL = try manager.writeCacheFile(category: .lyrics, key: "l1.lrc", data: Data(repeating: 5, count: 128))
        let offlineURL = try manager.writeOfflineDownload(filename: "track1.flac", data: Data(repeating: 4, count: 2048))

        let before = await manager.computeBreakdown()
        XCTAssertEqual(before.audioStreamBytes, 1536)
        XCTAssertEqual(before.artworkBytes, 256)
        XCTAssertEqual(before.lyricsBytes, 128)
        XCTAssertEqual(before.offlineDownloadsBytes, 2048)
        XCTAssertEqual(before.temporaryCacheBytes, 1920)

        try await manager.clearTemporaryCaches(activeProtectedURLs: [activeURL])

        XCTAssertFalse(FileManager.default.fileExists(atPath: streamURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: artworkURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: lyricsURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: activeURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: offlineURL.path))

        let after = await manager.computeBreakdown()
        XCTAssertEqual(after.audioStreamBytes, 512)
        XCTAssertEqual(after.artworkBytes, 0)
        XCTAssertEqual(after.lyricsBytes, 0)
        XCTAssertEqual(after.offlineDownloadsBytes, 2048)
    }

    func testDeleteAllOfflineDownloadsLeavesTemporaryCaches() async throws {
        let manager = StorageCacheManager(
            baseCacheURL: tempRoot.appendingPathComponent("Caches"),
            offlineDownloadsURL: tempRoot.appendingPathComponent("Offline")
        )
        let cacheURL = try manager.writeCacheFile(category: .artwork, key: "cover.jpg", data: Data(repeating: 1, count: 400))
        let offlineURL = try manager.writeOfflineDownload(filename: "song.flac", data: Data(repeating: 2, count: 4096))

        try await manager.deleteAllOfflineDownloads()

        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: offlineURL.path))
    }

    func testLRUEvictionRemovesOldestFilesWhenExceedingLimit() async throws {
        let manager = StorageCacheManager(
            baseCacheURL: tempRoot.appendingPathComponent("Caches"),
            offlineDownloadsURL: tempRoot.appendingPathComponent("Offline"),
            maxCacheBytes: 1500
        )
        let oldest = try manager.writeCacheFile(category: .audioStream, key: "old.opus", data: Data(repeating: 1, count: 1000))
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: oldest.path)
        let newest = try manager.writeCacheFile(category: .audioStream, key: "new.opus", data: Data(repeating: 2, count: 1000))

        XCTAssertFalse(FileManager.default.fileExists(atPath: oldest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: newest.path))
    }

    func testStreamDescriptorHonestQualityBadge() {
        let flac = StreamDescriptor(
            url: URL(string: "https://example.com/a.flac")!,
            codec: "flac",
            isLossless: true,
            bitDepth: 24,
            sampleRateHz: 48000,
            sourceKind: .jamendo
        )
        XCTAssertEqual(flac.honestQualityBadge, "FLAC 24-bit/48.0kHz")

        let opus = StreamDescriptor(
            url: URL(string: "https://example.com/a.opus")!,
            codec: "opus",
            bitrateKbps: 160,
            isLossless: false,
            sourceKind: .youtubeMusic
        )
        XCTAssertEqual(opus.honestQualityBadge, "OPUS 160kbps")
    }
}
