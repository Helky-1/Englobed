import Foundation

public enum LivePlaybackPolicy {
    public static let rebufferResumeSeconds: TimeInterval = 2
    public static let stallWatchdogSeconds: TimeInterval = 30

    public static func isWaiting(phase: LivePlaybackPhase, hasFirstFrame: Bool) -> Bool {
        switch phase {
        case .idle, .ended, .failed:
            return false
        case .loading, .seeking, .rebuffering, .stalled:
            return true
        case .playing, .paused:
            return !hasFirstFrame
        }
    }

    public static func shouldArmStallWatchdog(
        phase: LivePlaybackPhase,
        isChannel: Bool,
        isLive: Bool,
        hasEstablishedPlayback: Bool,
        hasFailure: Bool
    ) -> Bool {
        guard isChannel, isLive, hasEstablishedPlayback, !hasFailure else { return false }
        switch phase {
        case .rebuffering, .stalled(reconnecting: false):
            return true
        default:
            return false
        }
    }
}
