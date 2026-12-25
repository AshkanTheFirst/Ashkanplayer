import Foundation
import AshkanplayerCore

#if os(iOS)
import MediaPlayer
import UIKit

public final class NowPlayingBridge {
    private var lastArtworkURL: URL?
    private var cachedArtwork: MPMediaItemArtwork?

    public init() {}

    public func registerCommands(
        onPlay: @escaping () -> Void,
        onPause: @escaping () -> Void,
        onNext: @escaping () -> Void,
        onPrevious: @escaping () -> Void,
        onSeek: @escaping (TimeInterval) -> Void
    ) {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { _ in onPlay(); return .success }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { _ in onPause(); return .success }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { _ in onNext(); return .success }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { _ in onPrevious(); return .success }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            onSeek(posEvent.positionTime)
            return .success
        }
    }

    public func updateMetadata(
        track: Track?,
        stream: StreamDescriptor?,
        position: TimeInterval,
        duration: TimeInterval,
        isPlaying: Bool
    ) {
        guard let track else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if let cachedArtwork, lastArtworkURL == track.artworkURL {
            info[MPMediaItemPropertyArtwork] = cachedArtwork
        } else if let url = track.artworkURL, url != lastArtworkURL {
            lastArtworkURL = url
            Task.detached(priority: .utility) { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let image = UIImage(data: data) else { return }
                let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                await MainActor.run {
                    self?.cachedArtwork = artwork
                    var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                    updated[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
                }
            }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
#else
public final class NowPlayingBridge {
    public init() {}
    public func registerCommands(
        onPlay: @escaping () -> Void,
        onPause: @escaping () -> Void,
        onNext: @escaping () -> Void,
        onPrevious: @escaping () -> Void,
        onSeek: @escaping (TimeInterval) -> Void
    ) {}
    public func updateMetadata(
        track: Track?,
        stream: StreamDescriptor?,
        position: TimeInterval,
        duration: TimeInterval,
        isPlaying: Bool
    ) {}
}
#endif
