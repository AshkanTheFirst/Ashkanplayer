# Ashkanplayer iOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build **Ashkanplayer**, a personal, ad-free, subscription-free native iOS 18+ Spotify-style music player with plugin-based online streaming, dual-deck `MPVKit` audio playback, `LRCLIB` synced lyrics + offline iOS translation, automated Spotify Liked Songs/Playlist import, smart online recommendations, storage/cache management, and an unsigned `.ipa` GitHub Actions build pipeline for `PlumeImpactor`.

**Architecture:** Modular Swift Package + XcodeGen (`project.yml`) workspace split into five decoupled modules (`AshkanplayerCore`, `PluginEngine`, `AudioEngine`, `SpotifyImporter`, `AshkanplayerUI`) wired into the `Ashkanplayer` SwiftUI iOS target. Pure Swift business logic and parsers live in SwiftPM library targets so full `XCTest` suites run cleanly in CI via `swift test` / `xcodebuild test` before archiving `Ashkanplayer-unsigned.ipa`.

**Tech Stack:** Swift 5.10+, SwiftUI (iOS 18.0+), SwiftData, `MPVKit` (`https://github.com/mpvkit/MPVKit.git`), `Translation` framework (iOS 18.0+), `AVFoundation` / `MediaPlayer`, `WebKit` (`WKWebView`), `XcodeGen`, GitHub Actions (`macos-latest`).

**Spec:** [2026-12-25-ashkanplayer-ios-design.md](file:///C:/Users/Ashkan/.gemini/antigravity/scratch/Ashkanplayer/docs/superpowers/specs/2026-12-25-ashkanplayer-ios-design.md)

## Global Constraints

- App name: `Ashkanplayer`; Bundle identifier base: `com.ashkan.ashkanplayer`.
- Minimum deployment target: `iOS 18.0` (supports iPhone 17 / iOS 26/27+ and native `TranslationSession`).
- Sideloading compatibility: `project.yml` defaults `ENABLE_CARPLAY = NO` and `ENABLE_LIVE_ACTIVITY = NO`; CI archives with `CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, `CODE_SIGN_IDENTITY=""` and packages `Payload/Ashkanplayer.app` into `Ashkanplayer-unsigned.ipa` for `PlumeImpactor`.
- Zero server requirement: No self-hosted backend required; general streaming uses configurable public `Piped`/`Invidious` instances + custom plugin URL slot, alongside official `Jamendo` (`audioformat=flac`), `Internet Archive`, `SoundCloud` public endpoints, `LRCLIB`, `ListenBrainz`, and `MusicBrainz`.
- Anti-goals: Never bypass Spotify DRM/TOTP or YouTube `poToken` anti-bot challenges; never fake/upsample lossy streams as Lossless—always expose actual resolved codec/bitrate alongside user preference.
- Cache safety: `StorageCacheManager` separates temporary caches (`Library/Caches/Ashkanplayer`) from explicit Offline Downloads (`Documents/OfflineAudio`); clearing cache must never delete explicit Offline Downloads.
- Windows host note: `swift`/`xcodebuild` are unavailable on the local Windows workstation; structural validation runs locally and full `swift test` + `xcodebuild` archive verification runs in GitHub Actions `macos-latest`.

## Review Focus

- **Public Piped/Invidious instance 5xx, timeout, or malformed JSON mid-session:** `PipedInvidiousPlugin` must fail over sequentially across configured instances without clearing the active playback queue or throwing away valid results from healthy plugins (`Task 2`).
- **Clearing caches while a track is actively streaming or Offline Downloads exist:** `StorageCacheManager.clearTemporaryCaches(activeProtectedURLs:)` must delete temporary stream/artwork/lyrics files, skip any protected active URL, and leave `Documents/OfflineAudio` untouched (`Task 1`).
- **Expired CDN stream URLs after long pause & tracks shorter than Crossfade duration:** `StreamResolverCache` must evict stale URLs past TTL and transparently trigger re-resolution; `DualDeckTransitionPlanner` must clamp crossfade duration when track duration is shorter than configured crossfade (`Task 4`).
- **Enhanced LRC (`<mm:ss.xx>`) word tags, out-of-order timestamps, and empty lines in `LRCLIB` responses:** `LRCParser` must sort lines chronologically, strip/extract inline word timing tags cleanly, and return bounded active-line indices for any timestamp (`Task 3`).
- **Spotify re-import with duplicate URIs, missing optional CSV/JSON fields, and >100-track public URL warning:** `SpotifyExportParser` and `PlaylistMergeService` must merge non-destructively without duplicating tracks or crashing on missing album/ISRC fields, and flag >100-track public URL caps clearly (`Task 6`).

---

## File Structure

- `project.yml` — XcodeGen specification linking local Swift packages, `MPVKit`, `Ashkanplayer` app target, entitlements flags, and unit test target.
- `Packages/AshkanplayerCore/Package.swift` — SwiftPM manifest for `AshkanplayerCore`, `PluginEngine`, `AudioEngine`, `SpotifyImporter`, and their test targets.
- `Packages/AshkanplayerCore/Sources/AshkanplayerCore/`
  - `Models/MediaModels.swift` — `Track`, `Album`, `Artist`, `Playlist`, `MediaQualityTier`, `StreamDescriptor`, `AudioSourceKind`, `PlaybackSnapshot`.
  - `Models/LyricsModels.swift` — `LyricDocument`, `LyricLine`, `LyricWord`.
  - `Models/TasteModels.swift` — `TasteEvent`, `ListeningStatsSummary`, `UserPlaybackSettings`.
  - `Persistence/SwiftDataRecords.swift` — `@Model` classes (`LikedTrackRecord`, `PlaylistRecord`, `PlaylistTrackEntry`, `DownloadedTrackRecord`, `ListeningHistoryRecord`, `TasteAffinityRecord`, `PluginInstanceRecord`).
  - `Storage/StorageCacheManager.swift` — `CacheBreakdown`, `clearTemporaryCaches(activeProtectedURLs:)`, `deleteAllOfflineDownloads()`, LRU eviction.
- `Packages/AshkanplayerCore/Sources/PluginEngine/`
  - `Protocols/PluginProtocols.swift` — `MetadataProvider`, `AudioSourcePlugin`, `LyricsPlugin`, `RecommendationPlugin`.
  - `Plugins/PipedInvidiousPlugin.swift` — Multi-instance failover REST client for search, streams, album/artist browse, and Up-Next radio.
  - `Plugins/JamendoPlugin.swift` — Official Jamendo v3 REST client requesting `audioformat=flac` for lossless tier.
  - `Plugins/InternetArchivePlugin.swift` — Archive.org metadata JSON client resolving public `.flac` / `.mp3` files.
  - `Plugins/SoundCloudPublicPlugin.swift` — Optional configurable public fallback audio plugin.
  - `Plugins/MusicBrainzPlugin.swift` & `Plugins/iTunesSearchPlugin.swift` — Canonical metadata & artwork normalization.
  - `Plugins/LRCParser.swift` & `Plugins/LRCLIBPlugin.swift` — `LRCLIB` HTTP client + standard & enhanced LRC parser.
  - `Plugins/RecommendationPlugins.swift` — `ListenBrainzPlugin`, `DeezeriTunesChartPlugin`, `OnDeviceTasteEngine`, `SmartShuffleEngine`.
  - `PluginRegistry.swift` — Coordinates source-badged search, source-pinned playback, and strict ISRC/duration FLAC upgrade matching.
- `Packages/AshkanplayerCore/Sources/AudioEngine/`
  - `StreamResolverCache.swift` — Short-TTL thread-safe `actor` caching resolved CDN URLs with expiry re-resolution.
  - `DualDeckTransitionPlanner.swift` — Pure Swift state machine computing gapless vs. dual-deck crossfade/AutoMix volume/EQ ramps and clamping short tracks.
  - `EqualizerPresets.swift` — 10-band FFmpeg `af` filter builder & Spotify-style presets (Flat, Bass Boost, Electronic, Acoustic, Vocal, Rock).
  - `MPVPlayerService.swift` — Dual `mpv_handle` wrapper (`#if canImport(MPVKit)` real binding + fallback stub for simulator/non-mpv unit tests).
  - `AudioSessionCoordinator.swift` & `NowPlayingBridge.swift` — `AVAudioSession` `.playback`, interruptions, `MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`.
- `Packages/AshkanplayerCore/Sources/SpotifyImporter/`
  - `SpotifyExportParser.swift` — Parses `Exportify` CSV, `YourLibrary.json`, `Playlist*.json`, and public playlist HTML/oEmbed metadata.
  - `PlaylistMergeService.swift` — Non-destructive merge deduplicating by Spotify URI or normalized `(title, artist)`.
  - `TrackMatcher.swift` — Scores `(title, artist, album, duration, ISRC)` candidates from `PluginEngine` with uncertain-item queue.
- `App/AshkanplayerApp/`
  - `AshkanplayerApp.swift` — Entry point, `ModelContainer`, Share Sheet/Files `.csv`/`.json` `onOpenURL` handler, `AppCoordinator`.
  - `Theme/SpotifyTheme.swift` — Exact dark palette (`#121212`, `#181818`, `#282828`, `#1ED760`), typography, artwork dominant-color extractor.
  - `Components/` — `FloatingMiniPlayer.swift`, `ProceduralCanvasView.swift`, `TrackRowView.swift`, `SourceQualityBadge.swift`, `SpotifyWebImporterSheet.swift`.
  - `Screens/` — `MainTabView.swift`, `HomeView.swift`, `SearchView.swift`, `LibraryView.swift`, `PlaylistDetailView.swift`, `ArtistAlbumViews.swift`, `FullPlayerView.swift`, `LyricsView.swift`, `QueueView.swift`, `EqualizerView.swift`, `StorageCacheView.swift`, `SettingsView.swift`, `ImporterView.swift`, `PersonalStatsView.swift`.
- `.github/workflows/build-ipa.yml` — Runs `swift test`, generates Xcode project with `xcodegen`, builds iOS Simulator sanity check, archives unsigned `Ashkanplayer.app`, zips `Payload/` into `Ashkanplayer-unsigned.ipa`, uploads artifact.

---

### Task 1: Workspace Scaffold, `AshkanplayerCore` Domain Models, `SwiftData` Schema & `StorageCacheManager`

**Files:**
- Create: `Packages/AshkanplayerCore/Package.swift`
- Create: `Packages/AshkanplayerCore/Sources/AshkanplayerCore/Models/MediaModels.swift`
- Create: `Packages/AshkanplayerCore/Sources/AshkanplayerCore/Models/LyricsModels.swift`
- Create: `Packages/AshkanplayerCore/Sources/AshkanplayerCore/Models/TasteModels.swift`
- Create: `Packages/AshkanplayerCore/Sources/AshkanplayerCore/Persistence/SwiftDataRecords.swift`
- Create: `Packages/AshkanplayerCore/Sources/AshkanplayerCore/Storage/StorageCacheManager.swift`
- Test: `Packages/AshkanplayerCore/Tests/AshkanplayerCoreTests/StorageCacheManagerTests.swift`

**Interfaces:**
- Produces:
  - `Track`, `Album`, `Artist`, `Playlist`, `MediaQualityTier`, `StreamDescriptor`, `AudioSourceKind`, `LyricDocument`, `LyricLine`, `LyricWord`, `TasteEvent`, `UserPlaybackSettings`
  - `StorageCacheManager` (`computeBreakdown() async -> CacheBreakdown`, `clearTemporaryCaches(activeProtectedURLs: Set<URL>) async throws`, `deleteAllOfflineDownloads(activeProtectedURLs: Set<URL>) async throws`, `writeCacheFile(category:key:data:) throws -> URL`)

- [ ] **Step 1: Write `Packages/AshkanplayerCore/Package.swift` and failing `StorageCacheManagerTests`**

Create `Package.swift` with `platforms: [.iOS(.v18), .macOS(.v14)]` (allowing macOS `swift test` in CI without simulator overhead alongside iOS targets) and targets `AshkanplayerCore`, `PluginEngine`, `AudioEngine`, `SpotifyImporter`, plus their test targets.
Write `StorageCacheManagerTests.swift`:

```swift
func testClearTemporaryCachesPreservesOfflineDownloadsAndProtectedURLs() async throws {
    let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let manager = StorageCacheManager(baseCacheURL: tempRoot.appendingPathComponent("Caches"),
                                      offlineDownloadsURL: tempRoot.appendingPathComponent("Offline"))
    let streamURL = try manager.writeCacheFile(category: .audioStream, key: "s1.opus", data: Data(repeating: 1, count: 1024))
    let activeURL = try manager.writeCacheFile(category: .audioStream, key: "active.opus", data: Data(repeating: 2, count: 512))
    let artworkURL = try manager.writeCacheFile(category: .artwork, key: "art1.jpg", data: Data(repeating: 3, count: 256))
    let offlineURL = try manager.writeOfflineDownload(filename: "track1.flac", data: Data(repeating: 4, count: 2048))

    let before = await manager.computeBreakdown()
    XCTAssertEqual(before.audioStreamBytes, 1536)
    XCTAssertEqual(before.artworkBytes, 256)
    XCTAssertEqual(before.offlineDownloadsBytes, 2048)

    try await manager.clearTemporaryCaches(activeProtectedURLs: [activeURL])
    XCTAssertFalse(FileManager.default.fileExists(atPath: streamURL.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: artworkURL.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: activeURL.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: offlineURL.path))
}
```

- [ ] **Step 2: Verify test failure expectations**

Expected on CI `swift test --filter StorageCacheManagerTests`: FAIL (`StorageCacheManager` not defined).

- [ ] **Step 3: Implement domain models, `SwiftDataRecords.swift`, and `StorageCacheManager.swift`**

Implement:
- `MediaQualityTier` enum (`low`, `normal`, `high`, `veryHigh`, `lossless`) with human labels and target bitrate descriptions, plus `StreamDescriptor(url: URL, codec: String, bitrateKbps: Int?, isLossless: Bool, bitDepth: Int?, sampleRateHz: Int?, sourceKind: AudioSourceKind, expiresAt: Date?)`.
- `SwiftDataRecords.swift` wrapped in `#if canImport(SwiftData)` for cross-platform SwiftPM testability while providing full `@Model` schemas on iOS 18.
- `StorageCacheManager` separating `.audioStream`, `.artwork`, `.lyrics` subdirectories inside `baseCacheURL` from `offlineDownloadsURL`, enumerating file sizes accurately via `URLResourceKey.fileSizeKey`, enforcing LRU eviction when cache exceeds configurable `maxCacheBytes`, and skipping any URL in `activeProtectedURLs`.

- [ ] **Step 4: Verify test passes**

Run (in macOS CI or Xcode): `swift test --package-path Packages/AshkanplayerCore --filter StorageCacheManagerTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(core): add domain models, SwiftData records, and StorageCacheManager"
```

---

### Task 2: `PluginEngine` — Source Protocols, `PipedInvidiousPlugin`, `JamendoPlugin`, `InternetArchivePlugin` & `PluginRegistry`

**Files:**
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Protocols/PluginProtocols.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/PipedInvidiousPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/JamendoPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/InternetArchivePlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/SoundCloudPublicPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/MusicBrainzPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/iTunesSearchPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/PluginRegistry.swift`
- Test: `Packages/AshkanplayerCore/Tests/PluginEngineTests/PluginFailoverAndResolutionTests.swift`

**Interfaces:**
- Consumes: `Track`, `Album`, `Artist`, `Playlist`, `MediaQualityTier`, `StreamDescriptor`, `AudioSourceKind` from `AshkanplayerCore`.
- Produces:
  - `protocol MetadataProvider: Sendable` (`search(query: String, filter: AudioSourceKind?) async throws -> SearchResults`)
  - `protocol AudioSourcePlugin: Sendable` (`resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor`)
  - `actor PluginRegistry` (`searchAll(query:filter:)`, `resolveBestStream(for:preferredQuality:)`, `updatePipedInstances(_:)`, `setCustomResolverEndpoint(_:)`)

- [ ] **Step 1: Write failing `PluginFailoverAndResolutionTests`**

Use a mock `URLProtocol` subclass (`MockURLProtocol`) injected into `URLSessionConfiguration.ephemeral`:
1. `testPipedFailsOverOn503ToHealthyInstance()`: First Piped instance returns HTTP 503; second instance returns valid JSON with Opus 160kbps + AAC 256kbps audio streams; assert `resolveStream(for:preferredQuality: .veryHigh)` succeeds on second instance and picks 256kbps stream without throwing.
2. `testLosslessPreferenceSelectsJamendoFLACWhenExactTrackMatches()`: When Jamendo returns `audioformat=flac` stream and duration matches within ±3s, assert `StreamDescriptor.isLossless == true` and `codec == "FLAC"`.
3. `testStudioTrackDoesNotMismatchToLiveBootlegOnArchive()`: When `Track` is pinned to `.youtubeMusic` (`duration: 210s`) and Archive.org returns a `620s` live recording with similar title, `PluginRegistry` rejects cross-source upgrade and resolves via `.youtubeMusic`.

- [ ] **Step 2: Verify test failure expectations**

Expected on CI `swift test --filter PluginFailoverAndResolutionTests`: FAIL.

- [ ] **Step 3: Implement `PluginProtocols.swift`, all audio/metadata plugins, and `PluginRegistry.swift`**

- `PipedInvidiousPlugin`: Accepts `[URL]` of configurable Piped/Invidious base URLs, per-request 6s timeout, tries instances sequentially on network/5xx errors, selects highest audio-only stream matching `MediaQualityTier` (e.g., `low` <= 64kbps, `normal` <= 128kbps, `high`/`veryHigh`/`lossless` -> max available Opus/M4A without upsampling or mislabeling).
- `JamendoPlugin`: Queries `api.jamendo.com/v3.0/tracks` with `audioformat=flac` when `.lossless` is requested (marking `isLossless: true, codec: "FLAC"`), else `mp32`.
- `InternetArchivePlugin`: Queries `archive.org/advancedsearch.php` + `/metadata/{id}` for `.flac` / `.mp3` files.
- `PluginRegistry`: Runs parallel searches across enabled providers for `SearchView`, tagging every `Track` with `sourceKind`, and enforces strict ISRC or `(normalizedArtist, normalizedTitle, abs(durationDiff) <= 3.0)` before allowing cross-source FLAC upgrades.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --package-path Packages/AshkanplayerCore --filter PluginFailoverAndResolutionTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(plugins): implement Piped failover, Jamendo/Archive FLAC, and PluginRegistry"
```

---

### Task 3: Lyrics Engine (`LRCParser`, `LRCLIBPlugin`) & iOS 18+ `TranslationSession` Wrapper

**Files:**
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/LRCParser.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/LRCLIBPlugin.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/LyricsTranslationService.swift`
- Test: `Packages/AshkanplayerCore/Tests/PluginEngineTests/LRCParserTests.swift`

**Interfaces:**
- Consumes: `LyricDocument`, `LyricLine`, `LyricWord` from `AshkanplayerCore`.
- Produces:
  - `LRCParser.parse(_ rawLRC: String, plainFallback: String?) -> LyricDocument`
  - `LyricDocument.activeLineIndex(at time: TimeInterval) -> Int?`
  - `LRCLIBPlugin` (`fetchLyrics(title:artist:album:duration:)`)
  - `LyricsTranslationService` (`#if canImport(Translation)` programmatic `TranslationSession` line-by-line batch translator on iOS 18.0+)

- [ ] **Step 1: Write failing `LRCParserTests`**

Test standard `[mm:ss.xx]`, three-digit centiseconds `[mm:ss.xxx]`, multi-timestamp lines (`[00:10.00][01:20.00]Chorus`), out-of-order lines, empty instrumental lines, and Enhanced LRC inline word timing (`[00:12.00]<00:12.10>Hello <00:12.55>world`):

```swift
func testEnhancedLRCSortsChronologicallyAndExtractsWords() {
    let raw = """
    [00:20.00]Second line
    [00:10.00]<00:10.10>First <00:10.50>word
    """
    let doc = LRCParser.parse(raw, plainFallback: nil)
    XCTAssertEqual(doc.lines.count, 2)
    XCTAssertEqual(doc.lines[0].text, "First word")
    XCTAssertEqual(doc.lines[0].words.map(\.text), ["First", "word"])
    XCTAssertEqual(doc.lines[0].words.first?.startTime ?? 0, 10.10, accuracy: 0.01)
    XCTAssertEqual(doc.activeLineIndex(at: 15.0), 0)
    XCTAssertEqual(doc.activeLineIndex(at: 21.0), 1)
    XCTAssertNil(doc.activeLineIndex(at: 5.0))
}
```

- [ ] **Step 2: Verify test failure expectations**

Expected: FAIL (`LRCParser` not defined).

- [ ] **Step 3: Implement `LRCParser.swift`, `LRCLIBPlugin.swift`, and `LyricsTranslationService.swift`**

- `LRCParser` parses timestamps robustly with regex, handles both `[mm:ss.xx]` and `[mm:ss.xxx]`, splits `<mm:ss.xx>` enhanced word tokens into `[LyricWord]` while producing clean joined `line.text`, sorts ascending by `startTime`, and computes `endTime` from next line.
- `LRCLIBPlugin` queries `https://lrclib.net/api/get` with fallback to `/api/search` when exact match returns 404.
- `LyricsTranslationService` uses Apple's `TranslationSession` (`@available(iOS 18.0, *)`) to translate `[LyricLine]` cleanly into target locale (`fa-IR`, `en-US`, etc.) and caches translated lines in memory/disk.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --package-path Packages/AshkanplayerCore --filter LRCParserTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(lyrics): add LRCLIB client, enhanced LRC parser, and iOS 18 translation service"
```

---

### Task 4: Dual-Deck `AudioEngine` (`MPVKit`, Crossfade/AutoMix, 10-Band EQ, `StreamResolverCache`, `NowPlayingBridge`)

**Files:**
- Create: `Packages/AudioEngine/Package.swift` (or target inside `Packages/AshkanplayerCore/Package.swift` + `MPVKit` dependency in `project.yml`)
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/StreamResolverCache.swift`
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/DualDeckTransitionPlanner.swift`
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/EqualizerPresets.swift`
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/MPVPlayerService.swift`
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/AudioSessionCoordinator.swift`
- Create: `Packages/AshkanplayerCore/Sources/AudioEngine/NowPlayingBridge.swift`
- Test: `Packages/AshkanplayerCore/Tests/AudioEngineTests/DualDeckAndCacheTests.swift`

**Interfaces:**
- Consumes: `Track`, `StreamDescriptor`, `MediaQualityTier`, `UserPlaybackSettings` from `AshkanplayerCore`; `PluginRegistry` from `PluginEngine`.
- Produces:
  - `StreamResolverCache` (`cachedStream(for:quality:)`, `store(_:for:quality:)`, `invalidate(trackID:)`)
  - `DualDeckTransitionPlanner` (`computeTransition(currentDuration:remaining:configuredCrossfade:isSequentialAlbumTrack:autoMixEnabled:) -> TransitionPlan`)
  - `EqualizerPresets` (`ffmpegFilterString(bands:[Double], normalize:Bool) -> String`)
  - `MPVPlayerService` (`@Observable` playback controller managing queue, dual-deck crossfade, EQ, sleep timer, and live `StreamDescriptor` quality metadata)

- [ ] **Step 1: Write failing `DualDeckAndCacheTests`**

Test:
1. `testStreamResolverCacheExpiresStaleURL()`: Store a `StreamDescriptor` expiring in `t - 1s`; assert `cachedStream` returns `nil`.
2. `testCrossfadeClampedOnShortTracksAndSkippedForGaplessAlbum()`: If track duration is `8s` and configured crossfade is `12s`, assert effective crossfade clamps to `<= 3s` (never overlaps >40% of short track); when `isSequentialAlbumTrack == true` and `gaplessEnabled == true` (and `autoMixEnabled == false`), assert `.gapless` transition with `0s` overlap.
3. `testEqualizerFilterStringFormatsTenBandsAndLoudnorm()`: Given 10 band dB gains and `normalize: true`, assert valid `equalizer=...` + `loudnorm` FFmpeg `af` string.

- [ ] **Step 2: Verify test failure expectations**

Expected: FAIL.

- [ ] **Step 3: Implement `StreamResolverCache`, `DualDeckTransitionPlanner`, `EqualizerPresets`, `MPVPlayerService`, `AudioSessionCoordinator`, and `NowPlayingBridge`**

- `MPVPlayerService`: Uses `#if canImport(MPVKit)` for dual `mpv_handle` C-API lifecycle (`mpv_create`, `mpv_initialize`, `mpv_set_option_string`, `mpv_command` for `loadfile`, `af` equalizer/loudnorm updates, volume ramping across `activeDeck` & `nextDeck` on natural track completion), with `#if !canImport(MPVKit)` clean protocol-compatible fallback for macOS SwiftPM test runs.
- Configures `AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)` and binds `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --package-path Packages/AshkanplayerCore --filter DualDeckAndCacheTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(audio): add dual-deck MPVKit player, crossfade planner, EQ, and stream cache"
```

---

### Task 5: Discovery & Recommendation Engine (`ListenBrainzPlugin`, `PipedRadioPlugin`, `OnDeviceTasteEngine`, `SmartShuffleEngine`)

**Files:**
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/Plugins/RecommendationPlugins.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/OnDeviceTasteEngine.swift`
- Create: `Packages/AshkanplayerCore/Sources/PluginEngine/SmartShuffleEngine.swift`
- Test: `Packages/AshkanplayerCore/Tests/PluginEngineTests/RecommendationAndTasteTests.swift`

**Interfaces:**
- Consumes: `Track`, `TasteEvent` from `AshkanplayerCore`; `PipedInvidiousPlugin` from `PluginEngine`.
- Produces:
  - `OnDeviceTasteEngine` (`recordEvent(_:)`, `topArtists(limit:)`, `computePersonalWrapped(events:) -> ListeningStatsSummary`) — completely ignores events with `excludedFromTasteProfile == true`.
  - `SmartShuffleEngine` (`buildQueue(tracks:recommendations:smartShuffle:fewerRepeats:recentTrackIDs:) -> [Track]`)
  - `RecommendationCoordinator` (`buildHomeShelves(tasteEngine:) async -> [HomeShelf]`, `fetchRadioContinuation(seed:) async throws -> [Track]`)

- [ ] **Step 1: Write failing `RecommendationAndTasteTests`**

1. `testExcludedPlaylistEventsDoNotAffectTopArtists()`: Record 20 plays for Artist A (`excludedFromTasteProfile: true`) and 3 plays for Artist B (`excludedFromTasteProfile: false`); assert `topArtists(limit: 1)` returns Artist B.
2. `testFewerRepeatsDemotesRecentlyPlayedTracks()`: Pass 10 tracks with 3 in `recentTrackIDs` and `fewerRepeats: true`; assert non-recent tracks appear before recent tracks.
3. `testSmartShuffleInterleavesRecommendations()`: Pass 6 playlist tracks + 4 recommended tracks with `smartShuffle: true`; assert output length > 6 and recommended tracks are interleaved cleanly rather than clustered at index 0.

- [ ] **Step 2: Verify test failure expectations**

Expected: FAIL.

- [ ] **Step 3: Implement `RecommendationPlugins.swift`, `OnDeviceTasteEngine.swift`, and `SmartShuffleEngine.swift`**

- `ListenBrainzPlugin`: Queries `api.listenbrainz.org/1/explore/lb-radio` / similar-artist endpoints + MusicBrainz recordings.
- `DeezeriTunesChartPlugin`: Queries iTunes RSS / Deezer public `/chart` endpoints for `Trending` and genre mixes.
- `PipedRadioPlugin`: Uses Piped `/streams/{id}` `relatedStreams` for Spotify-like `Autoplay` and `Track Radio`.
- `RecommendationCoordinator`: Generates time-of-day `Daylist` shelf titles ("Chill Late Night Mix", "Upbeat Morning Focus", etc.), `Made For You`, and `Recommended for Today`.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --package-path Packages/AshkanplayerCore --filter RecommendationAndTasteTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(discovery): add ListenBrainz/Piped recommendations, taste engine, and Smart Shuffle"
```

---

### Task 6: `SpotifyImporter` (`Exportify` CSV, Official JSON, Public Playlist URL, Non-Destructive Merge, `TrackMatcher`)

**Files:**
- Create: `Packages/AshkanplayerCore/Sources/SpotifyImporter/SpotifyExportParser.swift`
- Create: `Packages/AshkanplayerCore/Sources/SpotifyImporter/PlaylistMergeService.swift`
- Create: `Packages/AshkanplayerCore/Sources/SpotifyImporter/TrackMatcher.swift`
- Test: `Packages/AshkanplayerCore/Tests/SpotifyImporterTests/SpotifyImporterTests.swift`

**Interfaces:**
- Consumes: `Track`, `Playlist` from `AshkanplayerCore`; `MetadataProvider` from `PluginEngine`.
- Produces:
  - `ImportedSpotifyEntry(spotifyURI: String?, title: String, artist: String, album: String?, durationSeconds: TimeInterval?, isrc: String?)`
  - `SpotifyExportParser.parseExportifyCSV(_ csv: String) throws -> [ImportedSpotifyEntry]`
  - `SpotifyExportParser.parseYourLibraryJSON(_ data: Data) throws -> [ImportedSpotifyEntry]`
  - `SpotifyExportParser.parsePlaylistJSON(_ data: Data) throws -> [(name: String, tracks: [ImportedSpotifyEntry])]`
  - `PlaylistMergeService.merge(existing: [Track], incoming: [Track]) -> MergeResult`
  - `TrackMatcher.match(_ entry: ImportedSpotifyEntry, candidates: [Track]) -> TrackMatchResult`

- [ ] **Step 1: Write failing `SpotifyImporterTests`**

Test:
1. `testParseExportifyCSVHandlesQuotedCommasAndMissingISRC()`: Parse standard Exportify header `"Track URI","Track Name","Album Name","Artist Name(s)","Release Date","Duration (ms)","Added By","Added At","Genres","Record Label","ISRC"` including quoted commas in title `"Hello, World"` and empty ISRC.
2. `testParseYourLibraryJSONExtractsLikedTracks()`: Parse Spotify's `{"tracks":[{"artist":"...","album":"...","track":"...","uri":"spotify:track:..."}]}` format cleanly.
3. `testNonDestructiveMergePreservesOrderAndDeduplicates()`: Existing playlist `[A, B]`, incoming `[B, C, A]`; assert merged order is `[A, B, C]` with `addedCount == 1`.
4. `testTrackMatcherPrefersExactArtistTitleAndDurationWithinTolerance()`: Scores candidate with matching artist+title+duration (`±3s`) higher than live remix with `+90s` difference.

- [ ] **Step 2: Verify test failure expectations**

Expected: FAIL.

- [ ] **Step 3: Implement `SpotifyExportParser.swift`, `PlaylistMergeService.swift`, and `TrackMatcher.swift`**

Include RFC-4180 compliant CSV state-machine parser (supporting quoted commas/newlines), JSON `Codable` decoders for `YourLibrary.json` and `Playlist1.json`, public `open.spotify.com/playlist/{id}` HTML/oEmbed parser returning a `isTruncatedAt100Cap` flag when `trackCount >= 100`, and normalized fuzzy matcher (stripping `"feat."`, `"(Remastered)"`, extra whitespace) + duration delta penalty.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --package-path Packages/AshkanplayerCore --filter SpotifyImporterTests` -> Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/AshkanplayerCore
git commit -m "feat(importer): add Exportify/JSON/URL parsers, merge service, and TrackMatcher"
```

---

### Task 7: `Ashkanplayer` App Shell, Spotify Dark Theme, Navigation, Mini/Full Player, Procedural `Canvas` & `LyricsView`

**Files:**
- Create: `App/AshkanplayerApp/AshkanplayerApp.swift`
- Create: `App/AshkanplayerApp/Theme/SpotifyTheme.swift`
- Create: `App/AshkanplayerApp/Components/FloatingMiniPlayer.swift`
- Create: `App/AshkanplayerApp/Components/ProceduralCanvasView.swift`
- Create: `App/AshkanplayerApp/Components/SourceQualityBadge.swift`
- Create: `App/AshkanplayerApp/Components/TrackRowView.swift`
- Create: `App/AshkanplayerApp/Screens/MainTabView.swift`
- Create: `App/AshkanplayerApp/Screens/HomeView.swift`
- Create: `App/AshkanplayerApp/Screens/SearchView.swift`
- Create: `App/AshkanplayerApp/Screens/FullPlayerView.swift`
- Create: `App/AshkanplayerApp/Screens/LyricsView.swift`

**Interfaces:**
- Consumes: `AshkanplayerCore`, `PluginEngine`, `AudioEngine`.
- Produces: Complete Spotify-matched dark navigation, floating mini-player with `@Namespace` `matchedGeometryEffect` expansion, procedural `Canvas` artwork motion background, live stream quality badge (`AAC 256kbps` / `FLAC 24-bit`), and `LyricsView` with tap-to-seek, iOS 18 `TranslationSession` toggle, and lyric-card image share.

- [ ] **Step 1: Implement `SpotifyTheme.swift` and `AshkanplayerApp.swift`**

Define exact Spotify visual tokens (`bgPrimary = #121212`, `bgElevated = #181818`, `bgHighlight = #282828`, `accentGreen = #1ED760`, `textSecondary = #B3B3B3`), `Color` dominant-palette extractor (`CIImage` area-average/k-means helper), and `AppCoordinator` initializing `SwiftData` `ModelContainer`, `PluginRegistry`, `MPVPlayerService`, and `StorageCacheManager`.

- [ ] **Step 2: Implement `MainTabView`, `HomeView`, `SearchView`, `FloatingMiniPlayer`, `FullPlayerView`, `ProceduralCanvasView`, and `LyricsView`**

- `HomeView`: Greeting header, 2-column quick-access grid (`Liked Songs` + recent playlists), `Daylist` dynamic card, `Recommended for Today`, `Made For You`, `Jump Back In`, and `Trending Charts`.
- `SearchView`: Category browse grid when idle; unified top results + source-filter chips (`All`, `YT Music`, `Jamendo FLAC`, `Archive FLAC`, `SoundCloud`) when typing.
- `FullPlayerView`: Edge-to-edge procedural `ProceduralCanvasView` (slow breathing scale/rotation + gradient mesh), scrubber, `Shuffle` / `Smart Shuffle` toggle, `Repeat` (`off`/`all`/`one`), live `SourceQualityBadge`, AirPlay route picker (`AVRoutePickerView`), Sleep Timer sheet, and inline expandable `LyricsView` preview card.
- `LyricsView`: Full-screen Spotify-colored backdrop, smooth `ScrollViewReader` auto-scroll, tap-to-seek line, `Translate` pill (`LyricsTranslationService`), and `Share` lyric card renderer (`ImageRenderer`).

- [ ] **Step 3: Verify Swift syntax & imports cleanly across all UI files**

Check all public symbol references against `AshkanplayerCore`, `PluginEngine`, and `AudioEngine`.

- [ ] **Step 4: Commit**

```bash
git add App/AshkanplayerApp
git commit -m "feat(ui): build Spotify-styled SwiftUI shell, Home, Search, Player, Canvas, and Lyrics"
```

---

### Task 8: Library, Detail Views, `SpotifyImporter` UI (`WKWebView` + Safari Handoff), `Equalizer`, `StorageCacheView`, `Settings` & `PersonalStatsView`

**Files:**
- Create: `App/AshkanplayerApp/Screens/LibraryView.swift`
- Create: `App/AshkanplayerApp/Screens/PlaylistDetailView.swift`
- Create: `App/AshkanplayerApp/Screens/ArtistAlbumViews.swift`
- Create: `App/AshkanplayerApp/Screens/QueueView.swift`
- Create: `App/AshkanplayerApp/Screens/EqualizerView.swift`
- Create: `App/AshkanplayerApp/Screens/StorageCacheView.swift`
- Create: `App/AshkanplayerApp/Screens/SettingsView.swift`
- Create: `App/AshkanplayerApp/Screens/ImporterView.swift`
- Create: `App/AshkanplayerApp/Screens/PersonalStatsView.swift`
- Create: `App/AshkanplayerApp/Components/SpotifyWebImporterSheet.swift`

**Interfaces:**
- Consumes: `SpotifyImporter`, `StorageCacheManager`, `EqualizerPresets`, `OnDeviceTasteEngine`.
- Produces: Complete user flows for managing Liked Songs, Playlists (including `Exclude from Taste Profile` & offline download toggles), drag-to-reorder `QueueView`, 10-band EQ sliders, `StorageCacheView` (live byte counters + **Clear Cache** keeping downloads + **Delete All Downloads**), `ImporterView` (`WKWebView` Exportify extractor + Safari/Files `.csv`/`.json` Share Sheet handoff + Public URL paste), and `SettingsView` (independent Wi-Fi/Cellular/Download quality tiers, editable Piped/Invidious instances, custom plugin URL).

- [ ] **Step 1: Implement `LibraryView`, `PlaylistDetailView`, `ArtistAlbumViews`, and `QueueView`**

Wire `PlaylistDetailView` with parallax header, `Play` + `Smart Shuffle` button, `Download All` toggle, `Exclude from Taste Profile` menu action, and track context sheet (`Add to Queue`, `Go to Artist`, `Go to Album`, `Download`, `Like`).

- [ ] **Step 2: Implement `ImporterView` and `SpotifyWebImporterSheet`**

- `SpotifyWebImporterSheet`: `UIViewRepresentable` wrapping `WKWebView` with `WKDownloadDelegate` intercepting CSV/JSON downloads directly into `SpotifyExportParser` + prominent **"Using Google/Apple login? Open Exportify in Safari & Share CSV back"** fallback button + `fileImporter` for `.csv`/`.json` and `onOpenURL` deep-link/Share-Sheet support.
- `TrackMatcher` progress bar and quick review modal for low-confidence matches.

- [ ] **Step 3: Implement `EqualizerView`, `StorageCacheView`, `SettingsView`, and `PersonalStatsView`**

- `StorageCacheView`: Shows formatted MB/GB per category (`Audio Stream Cache`, `Artwork Cache`, `Lyrics Cache`, `Offline Downloads`), `Clear Cache` button (`clearTemporaryCaches` preserving downloads), `Delete All Downloads` confirmation dialog, and cache size cap slider.
- `SettingsView`: `Media Quality` (`Low`, `Normal`, `High`, `Very High`, `Lossless`) separately for Wi-Fi / Cellular / Downloads, `Playback` (Crossfade 0–12s slider, AutoMix toggle, Gapless toggle, Volume Normalization), `Plugins & Instances` (add/reorder/test Piped & Invidious instances + custom plugin URL).

- [ ] **Step 4: Commit**

```bash
git add App/AshkanplayerApp
git commit -m "feat(ui): add Library, Importer, Equalizer, StorageCacheView, Settings, and Stats"
```

---

### Task 9: `XcodeGen` (`project.yml`), Info.plist & GitHub Actions Unsigned `.ipa` Workflow (`PlumeImpactor`)

**Files:**
- Create: `project.yml`
- Create: `App/AshkanplayerApp/Info.plist`
- Create: `App/AshkanplayerApp/Ashkanplayer.entitlements`
- Create: `.github/workflows/build-ipa.yml`
- Create: `README.md` (with Windows + `PlumeImpactor` + GitHub Actions sideload guide)

**Interfaces:**
- Consumes: `Packages/AshkanplayerCore` and `App/AshkanplayerApp`.
- Produces: Deterministic Xcode project generation (`xcodegen generate`), CI unit test verification (`swift test` + simulator build), and `Ashkanplayer-unsigned.ipa` downloadable artifact ready for `PlumeImpactor`.

- [ ] **Step 1: Write `project.yml`, `Info.plist`, and `Ashkanplayer.entitlements`**

Configure:
- `MARKETING_VERSION: 1.0.0`, `IPHONEOS_DEPLOYMENT_TARGET: 18.0`, `PRODUCT_BUNDLE_IDENTIFIER: com.ashkan.ashkanplayer`.
- `MPVKit` SwiftPM remote dependency (`https://github.com/mpvkit/MPVKit.git`, `from: "0.40.0"` or latest compatible tag) + local `AshkanplayerCore` package products (`AshkanplayerCore`, `PluginEngine`, `AudioEngine`, `SpotifyImporter`).
- `Info.plist`: `UIBackgroundModes` -> `audio`, `UTImportedTypeDeclarations` / `CFBundleDocumentTypes` for `.csv` & `.json` ("Open in Ashkanplayer"), `NSAppTransportSecurity` standard HTTPS.
- `ENABLE_CARPLAY = NO` & `ENABLE_LIVE_ACTIVITY = NO` build flags by default for free-ID `PlumeImpactor` compatibility.

- [ ] **Step 2: Write `.github/workflows/build-ipa.yml`**

Workflow steps on `macos-latest`:
1. `actions/checkout@v4`
2. Run pure-Swift unit tests: `swift test --package-path Packages/AshkanplayerCore`
3. Install `xcodegen` via `brew install xcodegen` and run `xcodegen generate`
4. Archive unsigned release app: `xcodebuild archive -project Ashkanplayer.xcodeproj -scheme Ashkanplayer -configuration Release -destination "generic/platform=iOS" -archivePath ./build/Ashkanplayer.xcarchive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""`
5. Package `Payload/Ashkanplayer.app` into `./build/Ashkanplayer-unsigned.ipa` and upload via `actions/upload-artifact@v4`.

- [ ] **Step 3: Verify `project.yml` and workflow syntax locally + commit**

Verify YAML structure and file paths on Windows with PowerShell (`Get-Content` / path checks) and commit:
```bash
git add project.yml App/AshkanplayerApp/Info.plist App/AshkanplayerApp/Ashkanplayer.entitlements .github/workflows/build-ipa.yml README.md
git commit -m "build(ci): configure XcodeGen and GitHub Actions unsigned IPA pipeline for PlumeImpactor"
```

---

## Self-Review Checklist
1. **Spec Coverage:** All v1 goals covered (Spotify-dark SwiftUI, Piped/Invidious + Jamendo/Archive/SoundCloud plugins, dual-deck `MPVKit` with EQ/Crossfade/AutoMix/Gapless, `LRCLIB` + iOS 18 `TranslationSession`, Spotify Importer with WKWebView + Safari Share Sheet + non-destructive merge, ListenBrainz/Piped/Charts + Taste Engine + Smart Shuffle, Storage & Cache clear controls, XcodeGen + GitHub Actions `.ipa` for `PlumeImpactor`). Phase 2 non-goals (`Jam`, `AI DJ`, `AI Playlist`) cleanly excluded.
2. **Type & Interface Consistency:** `StorageCacheManager.clearTemporaryCaches(activeProtectedURLs:)`, `PluginRegistry`, `MPVPlayerService`, `StreamResolverCache`, `DualDeckTransitionPlanner`, `LRCParser`, `SpotifyExportParser`, `PlaylistMergeService`, `TrackMatcher` match identically across `Interfaces` and `Task` steps.
3. **Review Focus Coverage:** All 5 high-risk failure modes have dedicated tests in Tasks 1, 2, 3, 4, and 6.
