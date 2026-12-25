# Ashkanplayer (Personal iOS Music App) — Architecture & Design Document

**Date:** 2026-12-25  
**App Name:** `Ashkanplayer`  
**Bundle ID Base:** `com.ashkan.ashkanplayer`  
**Target Platform:** iOS 18.0+ (Tested/targeted for modern iOS including iOS 26/27+ on iPhone 17, Swift / SwiftUI Native)  
**Build & Install Pipeline:** Windows host -> GitHub Actions (`macos-latest`) unsigned `.ipa` -> Sideload via `PlumeImpactor` (`Impactor`)  

---

## 1. Intent & Why

Build a personal, ad-free, subscription-free iOS music streaming application named **Ashkanplayer** that replicates the visual polish, playback fidelity controls, synced lyrics, smart recommendations, and core Premium experience of Spotify—without relying on a personal home server or a paid Spotify subscription—and allows importing existing Spotify **Liked Songs** and **Playlists** seamlessly.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
1. **Spotify-Exact Dark UI/UX on iOS:** Native SwiftUI interface matching Spotify's layout, dark palette (`#121212` surface, `#1ED760` / `#1DB954` accent), floating mini-player with `matchedGeometryEffect` expansion, swipe gestures, album/artist views, and bottom tab navigation (`Home`, `Search`, `Your Library`).
2. **Serverless Plugin-Based Online Streaming:** Zero home-server requirement. A modular `AudioSourcePlugin` system resolves tracks from free online platforms via configurable public community instances (`Piped` / `Invidious`) and official public APIs (`Jamendo`, `Internet Archive`, `SoundCloud` public endpoints).
3. **High-Fidelity Dual-Deck Audio Engine (`MPVKit` / `libmpv`):**
   - Native decoding of lossless and lossy formats (`FLAC`, `ALAC`, `WAV`, `AAC`, `Opus`, `MP3`).
   - Spotify-style **Media Quality** controls (`Low`, `Normal`, `High`, `Very High`, `Lossless`) configurable independently for **Wi-Fi**, **Cellular**, and **Downloads**, plus an honest live codec/bitrate badge showing the actual stream quality returned by the active plugin.
   - **Dual-Deck (`2x mpv_handle`) Playback:** Supports **Gapless playback**, **Crossfade (0–12s)** on natural track ends, **AutoMix** (smart dual-deck volume + EQ overlap curve without heavy BPM DSP), **10-band FFmpeg Equalizer** with presets, and **Volume Normalization**.
4. **Spotify-Style Time-Synced Lyrics & Offline Translation:**
   - Powered primarily by `LRCLIB` (`lrclib.net/api`) with support for standard LRC line-by-line sync and Enhanced LRC (`<mm:ss.xx>`) word-level highlights when present in the lyric payload.
   - Tap-to-seek per line, dynamic album-art gradient full-screen view, and **in-place offline/on-device lyric translation** using Apple's native `TranslationSession` (`iOS 18.0+`).
5. **Automated Spotify Migration (Playlists + Liked Songs):**
   - Supports **in-app `WKWebView`** AND **Safari + Share Sheet / Files handoff** (so Google/Apple SSO-authenticated Spotify accounts can export via `Exportify` in Safari and hand off the CSV directly to Ashkanplayer).
   - Supports official Spotify Data Export (`YourLibrary.json` / `Playlist*.json`), `Exportify` `.csv`, Public Playlist URL imports (up to Spotify's unauthenticated 100-track cap), and optional user-supplied Spotify OAuth PKCE.
   - **Non-destructive Merge** conflict policy on re-imports (appends missing tracks while keeping local edits and ordering).
6. **Smart Recommendations ("Suggested Songs" & Discovery):**
   - Combines **ListenBrainz**, **MusicBrainz**, **Piped/YouTube Music Up-Next & Radio seeds**, and **Deezer/iTunes public charts & related tracks** with an on-device **Taste Profile** engine.
   - Powers **Home Feed shelves** (`Made For You`, `Recommended for Today`, time-of-day `Daylist`-style mixes, `Jump Back In`), **Smart Shuffle**, **Fewer Repeats** shuffle, **Autoplay / Track Radio**, **Exclude from Taste Profile**, and local **Listening Stats / Personal Wrapped**.
7. **Storage & Cache Control + Native iOS Polish:**
   - Dedicated **Storage & Cache Manager** in Settings showing real byte sizes for **Stream/Temp Cache**, **Artwork Cache**, **Lyrics Cache**, and **Offline Downloads**, with one-tap **Clear Cache** (preserving explicit Offline Downloads) and **Delete All Offline Downloads**.
   - Lock Screen / Control Center (`MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`), `AirPlay`, `Sleep Timer`, procedural SwiftUI/Metal **`Canvas`-style** animated artwork & audio-reactive player backgrounds, and optional gated **Dynamic Island / Live Activities** (`ActivityKit`).
8. **Windows-to-iPhone Build Pipeline:** Generated via **XcodeGen (`project.yml`)** and built in **GitHub Actions (`macos-latest`)** to output an unsigned `.ipa` ready for `PlumeImpactor`.

### Non-Goals (Deferred to Phase 2)
- **Jam (Multi-user real-time listening sessions):** Requires relay/WebSocket backend infrastructure; deferred.
- **AI Playlist & AI DJ:** Requires external LLM / TTS API keys; deferred.
- **Self-Hosted Servers (Navidrome / Jellyfin / Subsonic):** Excluded from v1 per user choice.
- **App Store Distribution:** Personal sideload build only.

### Anti-Goals
- **No DRM Bypass or Anti-Bot Circumvention:** Never circumvent Spotify DRM, Widevine/FairPlay, spoof Spotify integrity/TOTP checks, or bypass YouTube `poToken`/bot challenges on-device.
- **No Fake "Lossless" Claims:** Never upsample or mislabel a 128–256kbps stream as Lossless. Display user quality *preference* in Settings and *actual resolved codec/bitrate* in the Now Playing badge.

---

## 3. Technical Constraints & Sideloading Realities

1. **Free-Tier Lossless Constraint:** No free, legal public streaming API serves the full commercial catalog in 24-bit/FLAC Lossless. Free mainstream sources accessed via Piped/Invidious typically top out at ~128–256kbps (Opus/AAC). Open archives like **Jamendo** (`audioformat=flac`) and **Internet Archive** provide true FLAC for their catalogs. The app honors the `Lossless` preference by selecting FLAC streams where available and playing them bit-perfectly via `MPVKit`, while transparently falling back to the highest available bitrate on general-catalog plugins.
2. **Sideloading via `PlumeImpactor` (Free Apple ID vs. Paid Developer Account):**
   - Free Apple ID provisioning (7-day refresh) **cannot** sign restricted entitlements such as **CarPlay** (`com.apple.developer.carplay-audio`) or **iCloud**, and may reject nested App Extensions (`WidgetKit`/`ActivityKit`) depending on bundle ID / App Group provisioning.
   - **Design Call:** Gate restricted entitlements (`ENABLE_CARPLAY = NO`, `ENABLE_LIVE_ACTIVITY = NO`) in `project.yml` so the default CI `.ipa` installs cleanly under a free Apple ID in `PlumeImpactor`, while allowing paid developer accounts to enable them with a flag flip.

---

## 4. Approaches Considered

### UI & Platform Framework
- **Option A: SwiftUI Native, iOS 18.0+ (Chosen)** — Best native gestures (`matchedGeometryEffect`, `AVAudioSession`, `MPRemoteCommandCenter`), native `TranslationSession` for offline/in-place lyric translation without external APIs, and clean `MPVKit` XCFramework linking.
- **Option B: Flutter (Rejected)** — Heavier binary and extra platform channel overhead for iOS audio lifecycle.

### Stream Extraction Strategy
- **Option A: Configurable Public Piped / Invidious Instances + Official Open APIs (Chosen)** — Clean REST JSON resolution with automatic instance failover, editable instance list + custom plugin URL slot in Settings, zero fragile `JavaScriptCore` deciphering or anti-bot challenge workarounds.
- **Option B: On-device `youtubei` JS deciphering / hidden WebView challenges (Rejected)** — Fragile across frequent YouTube player rotations and runs afoul of anti-bot challenges.

### Crossfade & AutoMix Complexity
- **Option A: Dual-Deck (`2x mpv_handle`) Smart Volume + EQ Crossfade (Chosen for v1)** — Real overlapping transitions on natural track endings with Gapless album mode, without heavy CPU/battery beat-grid DSP.
- **Option B: Full BPM / Beat-Grid DSP Analysis (Rejected for v1)** — High complexity and battery cost (`Accelerate`/vDSP lookahead decoding).

### Canvas Player Background
- **Option A: Procedural SwiftUI / Metal Artwork Motion & Gradient Visualizer (Chosen for v1)** — Lightweight, zero extra video bandwidth, matches Spotify's immersive full-screen vibe.
- **Option B: Looping Video CDN Playback (Rejected for v1)** — No free official Canvas MP4 source and high cellular/cache overhead.

---

## 5. System Architecture

### Module Layout (`XcodeGen Targets / Local Swift Packages`)

1. **`AshkanplayerCore` (Domain, Persistence & Cache)**
   - Models (`Track`, `Album`, `Artist`, `Playlist`, `MediaQualityTier`, `StreamDescriptor`, `LyricDocument`, `TasteEvent`, `CacheBreakdown`).
   - `SwiftData` models: `LikedTrackRecord`, `PlaylistRecord`, `DownloadedTrackRecord`, `ListeningHistoryRecord`, `TasteAffinityRecord`, `PluginInstanceRecord`.
   - `StorageCacheManager`: Separates **Audio Stream Cache**, **Artwork Cache**, **Lyrics Cache** (in `Library/Caches/Ashkanplayer`) from **Offline Downloads** (in `Documents/OfflineAudio`). Provides per-category byte calculation, auto-LRU eviction cap, **Clear Cache** (keeps downloads), and **Delete All Downloads**.

2. **`PluginEngine` (Metadata, Audio Sources, Lyrics, Recommendations)**
   - Protocols:
     - `MetadataProvider`: `search(query:sourceFilter:)`, `getArtist(id:)`, `getAlbum(id:)`, `getPlaylist(url:)`.
     - `AudioSourcePlugin`: `id`, `name`, `priority`, `supportedQualities`, `resolveStream(for track: Track, preferredQuality: MediaQualityTier) async throws -> StreamDescriptor`.
     - `LyricsPlugin`: `fetchLyrics(title:artist:album:duration:) async throws -> LyricDocument?`.
     - `RecommendationPlugin`: `getTrackRadio(seed:)`, `getSimilarArtists(artist:)`, `getTrendingCharts()`, `getHomeRecommendations(tasteProfile:)`.
   - **Search & Resolution Policy (Designer Call):**
     - `SearchView` presents unified top results with clear source badges (`YT Music`, `Jamendo FLAC`, `Archive FLAC`, `SoundCloud`) plus source-filter chips.
     - Each track pins to its resolved primary source. Speculative cross-source FLAC lookup on playback only triggers when high-confidence metadata matches (matching ISRC, or exact normalized artist + title + duration within ±3s) to prevent studio tracks from resolving to random live bootlegs.
   - **v1 Built-in Plugins:**
     - **Audio & Search:** `PipedInvidiousPlugin` (multi-instance failover + user-editable instance URLs + custom plugin endpoint setting), `JamendoPlugin` (real `FLAC` via `audioformat=flac`), `InternetArchivePlugin` (FLAC/MP3 public archive), `SoundCloudPublicPlugin` (optional fallback).
     - **Metadata Normalization:** `MusicBrainzPlugin` + `iTunesSearchPlugin`.
     - **Lyrics:** `LRCLIBPlugin` (`lrclib.net/api/get` & `/search`, parsing line LRC + optional `<mm:ss.xx>` enhanced LRC word timing) + native iOS 18+ `TranslationSession` inline translation.
     - **Recommendations:** `ListenBrainzPlugin` (`api.listenbrainz.org`), `PipedRadioPlugin` (Up-Next radio continuations), `DeezerPublicChartPlugin` / `iTunesChartPlugin`, and `OnDeviceTasteEngine` (weighted local affinity ignoring `Exclude from Taste Profile` items).

3. **`AudioEngine` (`MPVKit` Dual-Deck + iOS System Audio)**
   - `MPVPlayerService`: Manages two `mpv_handle` decks (`activeDeck`, `nextDeck`) for preloading, gapless album transitions, **Crossfade (0–12s)**, and **AutoMix** EQ/volume overlap on natural track completions; FFmpeg `af` filter chain for **10-band Equalizer** and `loudnorm` **Volume Normalization**.
   - `AudioSessionCoordinator`: `AVAudioSession` (`.playback`), interruption recovery, route change handling, `UIBackgroundModes: audio`.
   - `NowPlayingBridge`: `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` (play, pause, next, prev, scrub, like).
   - `StreamResolverCache`: Short-TTL memory cache with automatic transparent URL re-resolution on expiration.

4. **`SpotifyImporter` (Playlists & Liked Songs Migration)**
   - **Dual-Path Guided Extractor:**
     - In-app `WKWebView` with `WKDownloadDelegate` / JS blob interception for `Exportify` (CSV) and Spotify Data Export (`YourLibrary.json`, `Playlist*.json`).
     - **Safari + Share Sheet / Files Handoff** for users whose Spotify account uses **Google or Apple SSO** (since SSO providers block embedded `WKWebView`).
   - **Public Playlist URL Importer:** Parses `open.spotify.com/playlist/...` up to Spotify's 100-track unauthenticated cap and clearly guides users to `Exportify`/JSON/optional PKCE Client ID for larger playlists or `Liked Songs`.
   - **Re-Import Policy:** Non-destructive merge (adds new tracks, skips duplicates by Spotify URI / normalized title+artist, preserves manual edits).
   - **`TrackMatcher`:** Matches `(title, artist, album, duration, ISRC)` via `iTunesSearch` / `MusicBrainz` / `Piped` with confidence scoring and a manual-resolve queue for uncertain matches.

5. **`AshkanplayerUI` (SwiftUI Presentation Layer)**
   - **Visual System:** Spotify dark tokens, dynamic dominant-color extraction from album artwork, procedural SwiftUI/Metal **`Canvas`-style** animated backgrounds.
   - **Screens:** `HomeView`, `SearchView`, `LibraryView`, `PlaylistDetailView`, `ArtistView`, `AlbumView`, `MiniPlayerBar`, `FullPlayerView` (`matchedGeometryEffect`), `LyricsView` (synced + inline translation + share lyric card), `QueueView`, `EqualizerView`, `StorageCacheView`, `SettingsView`, `ImporterView`, `PersonalStatsView` (local Wrapped).

6. **CI/CD (`XcodeGen` + GitHub Actions)**
   - `project.yml` generates `Ashkanplayer.xcodeproj` cleanly.
   - `.github/workflows/build-ipa.yml` runs on `macos-latest`, resolves SwiftPM (`MPVKit`, etc.), archives with `CODE_SIGNING_ALLOWED=NO`, packages `Payload/Ashkanplayer.app` into `Ashkanplayer-unsigned.ipa`, and uploads the artifact for `PlumeImpactor`.

---

## 6. Builder Calls Summary & Readiness

- **Calls settled in this spec:**
  1. `iOS 18.0+` deployment target (fits user's iPhone 17 / modern iOS and enables native `TranslationSession`).
  2. Configurable public `Piped`/`Invidious` instances + custom plugin endpoint slot instead of fragile on-device YouTube JS deciphering.
  3. Dual-deck `MPVKit` smart volume/EQ crossfade & AutoMix (no heavy BPM DSP in v1); procedural SwiftUI/Metal Canvas backgrounds (no video CDN caching).
  4. Source-badged search + source-pinned playback with strict ISRC/duration matching before any cross-source FLAC upgrade.
  5. Safari + Share Sheet handoff alongside `WKWebView` for `Exportify` (handles Google/Apple SSO), honest 100-track public URL cap, and non-destructive merge on re-imports.
  6. Enhanced LRC word-timing parsing when present alongside `LRCLIB` line-sync (no unofficial lyric scraping).
  7. Dedicated **Storage & Cache Manager** separating clearable caches from Offline Downloads.
  8. Free-sideload-safe default `project.yml` flags (`ENABLE_CARPLAY = NO`, `ENABLE_LIVE_ACTIVITY = NO`, toggleable for paid Apple Developer accounts).
- **Left to Builder:** Exact SwiftUI spacing/animation curves, `MPVKit` C-API wrapper boilerplate, `TrackMatcher` fuzzy-matching score weights, and SwiftData migration helpers.
