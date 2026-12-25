import SwiftUI
import SwiftData
import Observation
import AshkanplayerCore
import PluginEngine
import AudioEngine
import SpotifyImporter

@MainActor
@Observable
final class AppCoordinator {
    let registry: PluginRegistry
    let playback: PlaybackController
    let cacheManager: StorageCacheManager
    let tasteEngine: OnDeviceTasteEngine
    let lyricsPlugin: LRCLIBPlugin
    let translationService: LyricsTranslationService
    let recommendationCoordinator: RecommendationCoordinator
    let audioSession: AudioSessionCoordinator
    let nowPlayingBridge: NowPlayingBridge

    var settings: UserPlaybackSettings {
        didSet { saveSettings() }
    }

    var isFullPlayerPresented: Bool = false
    var isLyricsPresented: Bool = false
    var isQueuePresented: Bool = false
    var isImporterPresented: Bool = false
    var pendingImportFileURL: URL?
    var homeShelves: [HomeShelf] = []
    var isLoadingHome: Bool = false
    var currentArtworkTint: Color = Color(hex: 0x22382A)

    private static let settingsKey = "ashkanplayer.user_playback_settings.v1"

    init() {
        let loadedSettings = Self.loadSettings()
        self.settings = loadedSettings
        self.cacheManager = StorageCacheManager(maxCacheBytes: loadedSettings.maxCacheBytes)
        let pipedURLs = loadedSettings.pipedInstances.compactMap(URL.init(string:))
        let pipedPlugin = PipedInvidiousPlugin(
            instances: pipedURLs.isEmpty ? UserPlaybackSettings.defaultPipedInstances.compactMap(URL.init(string:)) : pipedURLs
        )
        self.registry = PluginRegistry(pipedPlugin: pipedPlugin)
        self.tasteEngine = OnDeviceTasteEngine()
        self.lyricsPlugin = LRCLIBPlugin(cacheManager: cacheManager)
        self.translationService = LyricsTranslationService()
        self.recommendationCoordinator = RecommendationCoordinator(registry: registry)
        self.audioSession = AudioSessionCoordinator()
        self.nowPlayingBridge = NowPlayingBridge()
        self.playback = PlaybackController(
            registry: registry,
            deckFactory: { MPVDeck() }
        )

        applySettingsToEngine()
        wireAudioLifecycle()
    }

    private func wireAudioLifecycle() {
        audioSession.configureForMusicPlayback()
        audioSession.onPauseRequired = { [weak self] in
            Task { @MainActor [weak self] in self?.playback.pause() }
        }
        audioSession.onResumeAllowed = { [weak self] in
            Task { @MainActor [weak self] in self?.playback.play() }
        }

        nowPlayingBridge.registerCommands(
            onPlay: { [weak self] in Task { @MainActor [weak self] in self?.playback.play() } },
            onPause: { [weak self] in Task { @MainActor [weak self] in self?.playback.pause() } },
            onNext: { [weak self] in Task { @MainActor [weak self] in self?.playback.skipNext() } },
            onPrevious: { [weak self] in Task { @MainActor [weak self] in self?.playback.skipPrevious() } },
            onSeek: { [weak self] seconds in Task { @MainActor [weak self] in self?.playback.seek(to: seconds) } }
        )

        playback.onNowPlayingChanged = { [weak self] track, stream, pos, dur, playing in
            self?.nowPlayingBridge.updateMetadata(
                track: track,
                stream: stream,
                position: pos,
                duration: dur,
                isPlaying: playing
            )
        }

        playback.onTrackStarted = { [weak self] track in
            guard let self else { return }
            self.tasteEngine.recordEvent(TasteEvent(
                trackID: track.id,
                title: track.title,
                artist: track.artist,
                kind: .play,
                durationListened: min(30, track.duration)
            ))
            Task {
                let tint = await DominantColorExtractor.extractColor(from: track.artworkURL)
                await MainActor.run {
                    self.currentArtworkTint = tint
                }
            }
        }
    }

    func applySettingsToEngine() {
        playback.preferredQuality = settings.wifiQuality
        playback.crossfadeSeconds = settings.crossfadeSeconds
        playback.autoMixEnabled = settings.autoMixEnabled
        playback.gaplessEnabled = settings.gaplessEnabled
        playback.applyEqualizer(bandsDB: settings.equalizerBandsDB, normalize: settings.normalizeVolume)
        cacheManager.maxCacheBytes = settings.maxCacheBytes

        let urls = settings.pipedInstances.compactMap(URL.init(string:))
        let customURL = settings.customResolverEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            await registry.updatePipedInstances(urls)
            await registry.setCustomResolverEndpoint(customURL.isEmpty ? nil : URL(string: customURL))
        }
    }

    func refreshHomeShelves() async {
        guard !isLoadingHome else { return }
        isLoadingHome = true
        defer { isLoadingHome = false }
        homeShelves = await recommendationCoordinator.buildHomeShelves(tasteEngine: tasteEngine)
    }

    func toggleLike(track: Track, context: ModelContext) {
        let targetID = track.id
        let descriptor = FetchDescriptor<LikedTrackRecord>(predicate: #Predicate { $0.trackID == targetID })
        if let existing = try? context.fetch(descriptor).first {
            context.delete(existing)
            tasteEngine.recordEvent(TasteEvent(trackID: track.id, title: track.title, artist: track.artist, kind: .unlike))
        } else {
            context.insert(LikedTrackRecord(from: track))
            tasteEngine.recordEvent(TasteEvent(trackID: track.id, title: track.title, artist: track.artist, kind: .like))
        }
        try? context.save()
    }

    func isLiked(trackID: String, likedRecords: [LikedTrackRecord]) -> Bool {
        likedRecords.contains(where: { $0.trackID == trackID })
    }

    func handleIncomingFileURL(_ url: URL) {
        pendingImportFileURL = url
        isImporterPresented = true
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
        applySettingsToEngine()
    }

    private static func loadSettings() -> UserPlaybackSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(UserPlaybackSettings.self, from: data) else {
            return .default
        }
        return decoded
    }
}

@main
struct AshkanplayerApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(coordinator)
                .preferredColorScheme(.dark)
                .tint(SpotifyTheme.accentGreen)
                .onOpenURL { url in
                    coordinator.handleIncomingFileURL(url)
                }
        }
        .modelContainer(for: [
            LikedTrackRecord.self,
            PlaylistRecord.self,
            PlaylistTrackEntry.self,
            DownloadedTrackRecord.self,
            ListeningHistoryRecord.self,
            TasteAffinityRecord.self,
            PluginInstanceRecord.self
        ])
    }
}
