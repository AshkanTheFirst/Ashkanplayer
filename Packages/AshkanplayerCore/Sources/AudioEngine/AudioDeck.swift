import Foundation
import AshkanplayerCore
import PluginEngine

public protocol AudioDeck: AnyObject {
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }
    var isPlaying: Bool { get }
    var onTimeUpdate: ((TimeInterval, TimeInterval) -> Void)? { get set }
    var onTrackEnd: (() -> Void)? { get set }
    var onError: ((String) -> Void)? { get set }

    func load(url: URL, autoPlay: Bool)
    func play()
    func pause()
    func stop()
    func seek(to seconds: TimeInterval)
    func setVolume(_ volume: Double) // 0.0 ... 100.0
    func setAudioFilter(_ filterString: String)
}

public final class SilentStubDeck: AudioDeck {
    public var currentTime: TimeInterval = 0
    public var duration: TimeInterval = 0
    public var isPlaying: Bool = false
    public var onTimeUpdate: ((TimeInterval, TimeInterval) -> Void)?
    public var onTrackEnd: (() -> Void)?
    public var onError: ((String) -> Void)?

    public private(set) var lastLoadedURL: URL?
    public private(set) var lastVolume: Double = 100
    public private(set) var lastFilter: String = ""

    public init() {}

    public func load(url: URL, autoPlay: Bool) {
        lastLoadedURL = url
        currentTime = 0
        isPlaying = autoPlay
    }

    public func play() {
        isPlaying = true
    }

    public func pause() {
        isPlaying = false
    }

    public func stop() {
        isPlaying = false
        currentTime = 0
    }

    public func seek(to seconds: TimeInterval) {
        currentTime = max(0, seconds)
    }

    public func setVolume(_ volume: Double) {
        lastVolume = max(0, min(100, volume))
    }

    public func setAudioFilter(_ filterString: String) {
        lastFilter = filterString
    }
}
