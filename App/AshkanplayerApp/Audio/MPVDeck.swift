import Foundation
import AudioEngine

#if canImport(Libmpv)
import Libmpv

/// Real `libmpv`-backed audio deck using the LGPL `MPVKit` package.
public final class MPVDeck: AudioDeck {
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var isPlaying: Bool = false

    public var onTimeUpdate: ((TimeInterval, TimeInterval) -> Void)?
    public var onTrackEnd: (() -> Void)?
    public var onError: ((String) -> Void)?

    private var handle: OpaquePointer?
    private let eventQueue = DispatchQueue(label: "com.ashkan.ashkanplayer.mpv.events", qos: .userInitiated)
    private var isDestroyed = false

    public init() {
        setupHandle()
    }

    deinit {
        isDestroyed = true
        if let handle {
            mpv_set_wakeup_callback(handle, nil, nil)
            mpv_terminate_destroy(handle)
        }
    }

    private func setupHandle() {
        guard let mpv = mpv_create() else {
            onError?("Failed to allocate mpv handle.")
            return
        }
        handle = mpv

        mpv_set_option_string(mpv, "vid", "no")
        mpv_set_option_string(mpv, "audio-display", "no")
        mpv_set_option_string(mpv, "cache", "yes")
        mpv_set_option_string(mpv, "gapless-audio", "weak")
        mpv_set_option_string(mpv, "demuxer-max-bytes", "32MiB")

        let initStatus = mpv_initialize(mpv)
        guard initStatus >= 0 else {
            let message = String(cString: mpv_error_string(initStatus))
            onError?("mpv_initialize failed: \(message)")
            return
        }

        mpv_observe_property(mpv, 1, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 2, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 3, "pause", MPV_FORMAT_FLAG)

        let context = Unmanaged.passUnretained(self).toOpaque()
        mpv_set_wakeup_callback(mpv, { ptr in
            guard let ptr else { return }
            let deck = Unmanaged<MPVDeck>.fromOpaque(ptr).takeUnretainedValue()
            deck.drainEvents()
        }, context)
    }

    public func load(url: URL, autoPlay: Bool) {
        guard let handle else { return }
        mpv_set_property_string(handle, "pause", autoPlay ? "no" : "yes")
        let target = url.isFileURL ? url.path : url.absoluteString
        let args: [String?] = ["loadfile", target, "replace", nil]
        var cArgs = args.map { $0.flatMap { strdup($0) } }
        defer { cArgs.forEach { free($0) } }
        cArgs.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress {
                let constBase = UnsafeMutablePointer<UnsafePointer<CChar>?>(OpaquePointer(base))
                mpv_command(handle, constBase)
            }
        }
        isPlaying = autoPlay
    }

    public func play() {
        guard let handle else { return }
        mpv_set_property_string(handle, "pause", "no")
        isPlaying = true
    }

    public func pause() {
        guard let handle else { return }
        mpv_set_property_string(handle, "pause", "yes")
        isPlaying = false
    }

    public func stop() {
        guard let handle else { return }
        let args: [String?] = ["stop", nil]
        var cArgs = args.map { $0.flatMap { strdup($0) } }
        defer { cArgs.forEach { free($0) } }
        cArgs.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress {
                let constBase = UnsafeMutablePointer<UnsafePointer<CChar>?>(OpaquePointer(base))
                mpv_command(handle, constBase)
            }
        }
        isPlaying = false
        currentTime = 0
    }

    public func seek(to seconds: TimeInterval) {
        guard let handle else { return }
        let formatted = String(format: "%.3f", max(0, seconds))
        let args: [String?] = ["seek", formatted, "absolute", nil]
        var cArgs = args.map { $0.flatMap { strdup($0) } }
        defer { cArgs.forEach { free($0) } }
        cArgs.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress {
                let constBase = UnsafeMutablePointer<UnsafePointer<CChar>?>(OpaquePointer(base))
                mpv_command(handle, constBase)
            }
        }
        currentTime = max(0, seconds)
    }

    public func setVolume(_ volume: Double) {
        guard let handle else { return }
        let clamped = max(0, min(100, volume))
        mpv_set_property_string(handle, "volume", String(format: "%.1f", clamped))
    }

    public func setAudioFilter(_ filterString: String) {
        guard let handle else { return }
        mpv_set_property_string(handle, "af", filterString)
    }

    private func drainEvents() {
        eventQueue.async { [weak self] in
            guard let self, !self.isDestroyed, let handle = self.handle else { return }
            while !self.isDestroyed {
                guard let eventPtr = mpv_wait_event(handle, 0) else { break }
                let event = eventPtr.pointee
                if event.event_id == MPV_EVENT_NONE { break }

                switch event.event_id {
                case MPV_EVENT_PROPERTY_CHANGE:
                    guard let prop = event.data?.assumingMemoryBound(to: mpv_event_property.self).pointee,
                          let namePtr = prop.name else { continue }
                    let name = String(cString: namePtr)
                    if name == "time-pos", prop.format == MPV_FORMAT_DOUBLE,
                       let val = prop.data?.assumingMemoryBound(to: Double.self).pointee {
                        self.currentTime = val
                        self.onTimeUpdate?(self.currentTime, self.duration)
                    } else if name == "duration", prop.format == MPV_FORMAT_DOUBLE,
                              let val = prop.data?.assumingMemoryBound(to: Double.self).pointee {
                        self.duration = val
                        self.onTimeUpdate?(self.currentTime, self.duration)
                    } else if name == "pause", prop.format == MPV_FORMAT_FLAG,
                              let val = prop.data?.assumingMemoryBound(to: Int32.self).pointee {
                        self.isPlaying = (val == 0)
                    }

                case MPV_EVENT_END_FILE:
                    if let endInfo = event.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee {
                        if endInfo.reason == MPV_END_FILE_REASON_EOF {
                            self.onTrackEnd?()
                        } else if endInfo.reason == MPV_END_FILE_REASON_ERROR {
                            let errText = String(cString: mpv_error_string(endInfo.error))
                            self.onError?(errText)
                        }
                    }

                default:
                    break
                }
            }
        }
    }
}
#else
public final class MPVDeck: AudioDeck {
    private let fallback = SilentStubDeck()
    public var currentTime: TimeInterval { fallback.currentTime }
    public var duration: TimeInterval { fallback.duration }
    public var isPlaying: Bool { fallback.isPlaying }
    public var onTimeUpdate: ((TimeInterval, TimeInterval) -> Void)? {
        get { fallback.onTimeUpdate }
        set { fallback.onTimeUpdate = newValue }
    }
    public var onTrackEnd: (() -> Void)? {
        get { fallback.onTrackEnd }
        set { fallback.onTrackEnd = newValue }
    }
    public var onError: ((String) -> Void)? {
        get { fallback.onError }
        set { fallback.onError = newValue }
    }
    public init() {}
    public func load(url: URL, autoPlay: Bool) { fallback.load(url: url, autoPlay: autoPlay) }
    public func play() { fallback.play() }
    public func pause() { fallback.pause() }
    public func stop() { fallback.stop() }
    public func seek(to seconds: TimeInterval) { fallback.seek(to: seconds) }
    public func setVolume(_ volume: Double) { fallback.setVolume(volume) }
    public func setAudioFilter(_ filterString: String) { fallback.setAudioFilter(filterString) }
}
#endif
