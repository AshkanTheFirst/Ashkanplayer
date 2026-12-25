import Foundation
import Observation
import AshkanplayerCore
import PluginEngine

@MainActor
@Observable
public final class PlaybackController {
    public private(set) var queue: [Track] = []
    public private(set) var currentIndex: Int = -1
    public private(set) var currentStream: StreamDescriptor?
    public private(set) var isPlaying: Bool = false
    public private(set) var isBuffering: Bool = false
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var lastError: String?
    public var repeatMode: RepeatMode = .off
    public var isShuffleEnabled: Bool = false
    public var preferredQuality: MediaQualityTier = .veryHigh
    public var crossfadeSeconds: Double = 4.0
    public var autoMixEnabled: Bool = false
    public var gaplessEnabled: Bool = true
    public var normalizeVolume: Bool = true
    public var equalizerBandsDB: [Double] = Array(repeating: 0.0, count: 10)
    public private(set) var sleepTimerEndDate: Date?

    public var currentTrack: Track? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }

    public var upcomingTracks: [Track] {
        guard queue.indices.contains(currentIndex), currentIndex + 1 < queue.count else { return [] }
        return Array(queue[(currentIndex + 1)...])
    }

    public var onTrackStarted: ((Track) -> Void)?
    public var onNowPlayingChanged: ((Track?, StreamDescriptor?, TimeInterval, TimeInterval, Bool) -> Void)?

    private let registry: PluginRegistry
    private let streamCache: StreamResolverCache
    private var primaryDeck: AudioDeck
    private var standbyDeck: AudioDeck
    private var preloadedNextTrackID: String?
    private var preloadedNextStream: StreamDescriptor?
    private var isCrossfading: Bool = false
    private var sleepTimerTask: Task<Void, Never>?

    public init(
        registry: PluginRegistry,
        streamCache: StreamResolverCache = StreamResolverCache(),
        deckFactory: () -> AudioDeck = { SilentStubDeck() }
    ) {
        self.registry = registry
        self.streamCache = streamCache
        self.primaryDeck = deckFactory()
        self.standbyDeck = deckFactory()
        attachCallbacks(to: primaryDeck)
    }

    public func playTrack(_ track: Track, inQueue newQueue: [Track]? = nil) {
        if let newQueue, !newQueue.isEmpty {
            queue = newQueue
            currentIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        } else {
            queue = [track]
            currentIndex = 0
        }
        Task {
            await startTrack(at: currentIndex, retryOnExpire: true)
        }
    }

    public func enqueue(_ track: Track, playNext: Bool = false) {
        if queue.isEmpty {
            playTrack(track)
            return
        }
        if playNext && queue.indices.contains(currentIndex) {
            queue.insert(track, at: currentIndex + 1)
        } else {
            queue.append(track)
        }
    }

    public func removeFromQueue(at offsets: IndexSet) {
        let playingID = currentTrack?.id
        for idx in offsets.sorted(by: >) where queue.indices.contains(idx) {
            queue.remove(at: idx)
        }
        if let playingID, let newIdx = queue.firstIndex(where: { $0.id == playingID }) {
            currentIndex = newIdx
        } else if queue.isEmpty {
            currentIndex = -1
            stop()
        } else {
            currentIndex = min(currentIndex, queue.count - 1)
        }
    }

    public func moveQueueItems(from source: IndexSet, to destination: Int) {
        let playingID = currentTrack?.id
        let movingItems = source.sorted().compactMap { queue.indices.contains($0) ? queue[$0] : nil }
        for idx in source.sorted(by: >) where queue.indices.contains(idx) {
            queue.remove(at: idx)
        }
        let adjustedDestination = destination - source.filter { $0 < destination }.count
        let clampedDestination = max(0, min(queue.count, adjustedDestination))
        queue.insert(contentsOf: movingItems, at: clampedDestination)
        if let playingID, let newIdx = queue.firstIndex(where: { $0.id == playingID }) {
            currentIndex = newIdx
        }
    }

    public func replaceQueue(_ newQueue: [Track]) {
        let playingID = currentTrack?.id
        queue = newQueue
        if let playingID, let idx = newQueue.firstIndex(where: { $0.id == playingID }) {
            currentIndex = idx
        }
    }

    public func togglePlayPause() {
        if isPlaying {
            primaryDeck.pause()
            if isCrossfading { standbyDeck.pause() }
            isPlaying = false
            emitNowPlaying()
        } else {
            if currentTrack == nil, !queue.isEmpty {
                Task { await startTrack(at: 0, retryOnExpire: true) }
            } else {
                primaryDeck.play()
                isPlaying = true
                emitNowPlaying()
            }
        }
    }

    public func play() {
        guard !isPlaying else { return }
        togglePlayPause()
    }

    public func pause() {
        guard isPlaying else { return }
        togglePlayPause()
    }

    public func stop() {
        primaryDeck.stop()
        standbyDeck.stop()
        isPlaying = false
        isCrossfading = false
        currentTime = 0
        emitNowPlaying()
    }

    public func seek(to seconds: TimeInterval) {
        let clamped = duration > 0 ? max(0, min(duration, seconds)) : max(0, seconds)
        primaryDeck.seek(to: clamped)
        currentTime = clamped
        emitNowPlaying()
    }

    public func skipNext() {
        guard !queue.isEmpty else { return }
        standbyDeck.stop()
        isCrossfading = false

        if repeatMode == .one, queue.indices.contains(currentIndex) {
            Task { await startTrack(at: currentIndex, retryOnExpire: true) }
            return
        }
        let nextIndex = currentIndex + 1
        if nextIndex < queue.count {
            currentIndex = nextIndex
            Task { await startTrack(at: nextIndex, retryOnExpire: true) }
        } else if repeatMode == .all {
            currentIndex = 0
            Task { await startTrack(at: 0, retryOnExpire: true) }
        } else {
            stop()
        }
    }

    public func skipPrevious() {
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        let prevIndex = currentIndex - 1
        if prevIndex >= 0 {
            currentIndex = prevIndex
            Task { await startTrack(at: prevIndex, retryOnExpire: true) }
        } else {
            seek(to: 0)
        }
    }

    public func applyEqualizer(bandsDB: [Double], normalize: Bool) {
        equalizerBandsDB = bandsDB
        normalizeVolume = normalize
        let filter = EqualizerPresets.ffmpegFilterString(bands: bandsDB, normalize: normalize)
        primaryDeck.setAudioFilter(filter)
        standbyDeck.setAudioFilter(filter)
    }

    public func setSleepTimer(minutes: Int?) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        guard let minutes, minutes > 0 else {
            sleepTimerEndDate = nil
            return
        }
        let target = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimerEndDate = target
        sleepTimerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.pause()
                self?.sleepTimerEndDate = nil
            }
        }
    }

    // MARK: - Resolution & Dual-Deck Transitions

    private func startTrack(at index: Int, retryOnExpire: Bool) async {
        guard queue.indices.contains(index) else { return }
        let track = queue[index]
        lastError = nil
        isBuffering = true
        currentTime = 0
        duration = track.duration
        preloadedNextTrackID = nil
        preloadedNextStream = nil
        isCrossfading = false

        do {
            let descriptor = try await resolveDescriptor(for: track)
            currentStream = descriptor
            let filter = EqualizerPresets.ffmpegFilterString(bands: equalizerBandsDB, normalize: normalizeVolume)
            primaryDeck.setAudioFilter(filter)
            primaryDeck.setVolume(100)
            primaryDeck.load(url: descriptor.url, autoPlay: true)
            isPlaying = true
            isBuffering = false
            onTrackStarted?(track)
            emitNowPlaying()
            await preloadUpcomingIfAvailable()
        } catch {
            if retryOnExpire {
                await streamCache.invalidate(trackID: track.id)
                await startTrack(at: index, retryOnExpire: false)
                return
            }
            isBuffering = false
            isPlaying = false
            lastError = error.localizedDescription
            emitNowPlaying()
        }
    }

    private func resolveDescriptor(for track: Track) async throws -> StreamDescriptor {
        if let cached = await streamCache.cachedStream(for: track.id, quality: preferredQuality) {
            return cached
        }
        let resolved = try await registry.resolveBestStream(for: track, preferredQuality: preferredQuality)
        await streamCache.store(resolved, for: track.id, quality: preferredQuality)
        return resolved
    }

    private func preloadUpcomingIfAvailable() async {
        let nextIndex = currentIndex + 1
        guard queue.indices.contains(nextIndex) else { return }
        let nextTrack = queue[nextIndex]
        guard nextTrack.id != preloadedNextTrackID else { return }
        if let stream = try? await resolveDescriptor(for: nextTrack) {
            preloadedNextTrackID = nextTrack.id
            preloadedNextStream = stream
            standbyDeck.load(url: stream.url, autoPlay: false)
            standbyDeck.setVolume(0)
        }
    }

    private func handleTimeUpdate(time: TimeInterval, total: TimeInterval) {
        currentTime = time
        if total > 0 { duration = total }
        emitNowPlaying()

        guard duration > 0, currentIndex + 1 < queue.count else { return }
        let remaining = max(0, duration - time)
        let currentAlbum = currentTrack?.album
        let nextTrack = queue[currentIndex + 1]
        let isSequential = (currentAlbum != nil && currentAlbum == nextTrack.album)

        let plan = DualDeckTransitionPlanner.computeTransition(
            currentDuration: duration,
            remaining: remaining,
            configuredCrossfade: crossfadeSeconds,
            isSequentialAlbumTrack: isSequential,
            gaplessEnabled: gaplessEnabled,
            autoMixEnabled: autoMixEnabled,
            nextDuration: nextTrack.duration > 0 ? nextTrack.duration : nil
        )

        if plan.shouldTriggerNow && (plan.mode == .crossfade || plan.mode == .autoMix) && preloadedNextStream != nil {
            if !isCrossfading {
                isCrossfading = true
                let incomingFilter = EqualizerPresets.ffmpegFilterString(
                    bands: equalizerBandsDB,
                    normalize: normalizeVolume,
                    autoMixHighPass: plan.mode == .autoMix
                )
                standbyDeck.setAudioFilter(incomingFilter)
                standbyDeck.play()
            }
            primaryDeck.setVolume(plan.outgoingGain * 100.0)
            standbyDeck.setVolume(plan.incomingGain * 100.0)
        }
    }

    private func handleTrackEnded() {
        if isCrossfading, let nextStream = preloadedNextStream, currentIndex + 1 < queue.count {
            let oldPrimary = primaryDeck
            oldPrimary.stop()
            oldPrimary.onTimeUpdate = nil
            oldPrimary.onTrackEnd = nil
            oldPrimary.onError = nil

            primaryDeck = standbyDeck
            standbyDeck = oldPrimary
            attachCallbacks(to: primaryDeck)
            let flatFilter = EqualizerPresets.ffmpegFilterString(bands: equalizerBandsDB, normalize: normalizeVolume)
            primaryDeck.setAudioFilter(flatFilter)
            primaryDeck.setVolume(100)

            currentIndex += 1
            currentStream = nextStream
            isCrossfading = false
            preloadedNextStream = nil
            preloadedNextTrackID = nil
            if let track = currentTrack {
                onTrackStarted?(track)
            }
            emitNowPlaying()
            Task { await preloadUpcomingIfAvailable() }
        } else {
            skipNext()
        }
    }

    private func attachCallbacks(to deck: AudioDeck) {
        deck.onTimeUpdate = { [weak self] time, total in
            Task { @MainActor [weak self] in
                self?.handleTimeUpdate(time: time, total: total)
            }
        }
        deck.onTrackEnd = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleTrackEnded()
            }
        }
        deck.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                self?.lastError = message
                self?.isBuffering = false
            }
        }
    }

    private func emitNowPlaying() {
        onNowPlayingChanged?(currentTrack, currentStream, currentTime, duration, isPlaying)
    }
}
