import Foundation

#if os(iOS)
import AVFoundation

public final class AudioSessionCoordinator {
    public var onPauseRequired: (() -> Void)?
    public var onResumeAllowed: (() -> Void)?

    public init() {}

    public func configureForMusicPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
            try session.setActive(true)
        } catch {
            // Audio session failures are surfaced through playback error logs on device.
        }
        observeNotifications()
    }

    private func observeNotifications() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            switch type {
            case .began:
                self?.onPauseRequired?()
            case .ended:
                let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                if AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume) {
                    self?.onResumeAllowed?()
                }
            @unknown default:
                break
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let rawReason = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else { return }
            if reason == .oldDeviceUnavailable {
                self?.onPauseRequired?()
            }
        }
    }
}
#else
public final class AudioSessionCoordinator {
    public var onPauseRequired: (() -> Void)?
    public var onResumeAllowed: (() -> Void)?
    public init() {}
    public func configureForMusicPlayback() {}
}
#endif
