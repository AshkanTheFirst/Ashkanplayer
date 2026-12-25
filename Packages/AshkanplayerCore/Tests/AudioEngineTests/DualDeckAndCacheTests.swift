import XCTest
import AshkanplayerCore
@testable import AudioEngine

final class DualDeckAndCacheTests: XCTestCase {
    func testStreamResolverCacheExpiresStaleURL() async {
        let cache = StreamResolverCache(defaultTTL: 600)
        let expired = StreamDescriptor(
            url: URL(string: "https://cdn.example/expired.opus")!,
            codec: "opus",
            bitrateKbps: 160,
            isLossless: false,
            sourceKind: .youtubeMusic,
            expiresAt: Date(timeIntervalSinceNow: -1)
        )
        await cache.store(expired, for: "yt:1", quality: .veryHigh)
        let result = await cache.cachedStream(for: "yt:1", quality: .veryHigh)
        XCTAssertNil(result)

        let fresh = StreamDescriptor(
            url: URL(string: "https://cdn.example/fresh.flac")!,
            codec: "FLAC",
            isLossless: true,
            sourceKind: .jamendo,
            expiresAt: Date(timeIntervalSinceNow: 300)
        )
        await cache.store(fresh, for: "jamendo:2", quality: .lossless)
        let hit = await cache.cachedStream(for: "jamendo:2", quality: .lossless)
        XCTAssertEqual(hit?.url.absoluteString, "https://cdn.example/fresh.flac")
    }

    func testCrossfadeClampedOnShortTracksAndSkippedForGaplessAlbum() {
        let shortPlan = DualDeckTransitionPlanner.computeTransition(
            currentDuration: 8.0,
            remaining: 2.0,
            configuredCrossfade: 12.0,
            isSequentialAlbumTrack: false,
            gaplessEnabled: true,
            autoMixEnabled: false
        )
        XCTAssertEqual(shortPlan.mode, .crossfade)
        XCTAssertLessThanOrEqual(shortPlan.effectiveCrossfadeSeconds, 3.0)
        XCTAssertEqual(shortPlan.effectiveCrossfadeSeconds, 3.0, accuracy: 0.01)

        let gaplessPlan = DualDeckTransitionPlanner.computeTransition(
            currentDuration: 200.0,
            remaining: 4.0,
            configuredCrossfade: 8.0,
            isSequentialAlbumTrack: true,
            gaplessEnabled: true,
            autoMixEnabled: false
        )
        XCTAssertEqual(gaplessPlan.mode, .gapless)
        XCTAssertEqual(gaplessPlan.effectiveCrossfadeSeconds, 0.0)
        XCTAssertFalse(gaplessPlan.shouldTriggerNow)

        let autoMixPlan = DualDeckTransitionPlanner.computeTransition(
            currentDuration: 200.0,
            remaining: 2.5,
            configuredCrossfade: 5.0,
            isSequentialAlbumTrack: true,
            gaplessEnabled: true,
            autoMixEnabled: true
        )
        XCTAssertEqual(autoMixPlan.mode, .autoMix)
        XCTAssertTrue(autoMixPlan.shouldTriggerNow)
        XCTAssertGreaterThan(autoMixPlan.incomingGain, 0)
        XCTAssertGreaterThan(autoMixPlan.outgoingGain, 0)
    }

    func testEqualizerFilterStringFormatsTenBandsAndLoudnorm() {
        let bands: [Double] = [6, 3, 0, 0, -2, 0, 0, 2, 4, 5]
        let filter = EqualizerPresets.ffmpegFilterString(bands: bands, normalize: true)
        XCTAssertTrue(filter.contains("equalizer=f=31:"))
        XCTAssertTrue(filter.contains("g=6.0"))
        XCTAssertTrue(filter.contains("equalizer=f=16000:"))
        XCTAssertTrue(filter.contains("loudnorm="))
    }
}
