import Foundation

public enum TransitionMode: Equatable, Sendable {
    case gapless
    case crossfade
    case autoMix
}

public struct TransitionPlan: Equatable, Sendable {
    public let mode: TransitionMode
    public let effectiveCrossfadeSeconds: Double
    public let shouldTriggerNow: Bool
    public let outgoingGain: Double
    public let incomingGain: Double

    public init(
        mode: TransitionMode,
        effectiveCrossfadeSeconds: Double,
        shouldTriggerNow: Bool,
        outgoingGain: Double,
        incomingGain: Double
    ) {
        self.mode = mode
        self.effectiveCrossfadeSeconds = effectiveCrossfadeSeconds
        self.shouldTriggerNow = shouldTriggerNow
        self.outgoingGain = outgoingGain
        self.incomingGain = incomingGain
    }
}

public enum DualDeckTransitionPlanner {
    /// Computes gapless vs. crossfade vs. AutoMix deck transition behavior.
    /// Clamps crossfade safely on short tracks so overlap never consumes more than 40% of a track
    /// (and caps tracks shorter than 10s at 3.0s).
    public static func computeTransition(
        currentDuration: TimeInterval,
        remaining: TimeInterval,
        configuredCrossfade: Double,
        isSequentialAlbumTrack: Bool,
        gaplessEnabled: Bool,
        autoMixEnabled: Bool,
        nextDuration: TimeInterval? = nil
    ) -> TransitionPlan {
        // Sequential album tracks stay gapless unless user explicitly enables AutoMix.
        if isSequentialAlbumTrack && gaplessEnabled && !autoMixEnabled {
            return TransitionPlan(
                mode: .gapless,
                effectiveCrossfadeSeconds: 0,
                shouldTriggerNow: remaining <= 0.15,
                outgoingGain: 1.0,
                incomingGain: 1.0
            )
        }

        let clampedConfig = max(0, min(12.0, configuredCrossfade))
        if clampedConfig <= 0.01 && !autoMixEnabled {
            return TransitionPlan(
                mode: .gapless,
                effectiveCrossfadeSeconds: 0,
                shouldTriggerNow: remaining <= 0.15,
                outgoingGain: 1.0,
                incomingGain: 1.0
            )
        }

        let baseDuration = autoMixEnabled ? max(clampedConfig, 5.0) : clampedConfig
        let shortestDuration: TimeInterval
        if let nextDuration, nextDuration > 0 {
            shortestDuration = min(currentDuration, nextDuration)
        } else {
            shortestDuration = currentDuration
        }

        var effective = baseDuration
        if shortestDuration > 0 {
            let maxRatio = shortestDuration * 0.4
            effective = min(effective, maxRatio)
            if shortestDuration < 10.0 {
                effective = min(effective, 3.0)
            }
        }
        effective = max(0, effective)

        let mode: TransitionMode = autoMixEnabled ? .autoMix : .crossfade
        guard effective > 0.01 else {
            return TransitionPlan(
                mode: .gapless,
                effectiveCrossfadeSeconds: 0,
                shouldTriggerNow: remaining <= 0.15,
                outgoingGain: 1.0,
                incomingGain: 1.0
            )
        }

        let shouldTrigger = remaining <= effective && remaining >= 0
        if !shouldTrigger {
            return TransitionPlan(
                mode: mode,
                effectiveCrossfadeSeconds: effective,
                shouldTriggerNow: false,
                outgoingGain: 1.0,
                incomingGain: 0.0
            )
        }

        let progress = max(0.0, min(1.0, 1.0 - (remaining / effective)))
        // Equal-power crossfade curve feels much smoother than linear.
        let angle = progress * (.pi / 2.0)
        let outgoing = cos(angle)
        let incoming = sin(angle)

        return TransitionPlan(
            mode: mode,
            effectiveCrossfadeSeconds: effective,
            shouldTriggerNow: true,
            outgoingGain: outgoing,
            incomingGain: incoming
        )
    }
}
