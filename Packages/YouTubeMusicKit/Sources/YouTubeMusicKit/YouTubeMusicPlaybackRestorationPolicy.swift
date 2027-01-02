import Foundation

public enum YouTubeMusicPlaybackPhase: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case ended
    case failed
}

public enum YouTubeMusicPlaybackRestoration: Equatable, Sendable {
    case loaded
    case ended
    case failed
    case ignore

    public var allowsPrefetch: Bool {
        self == .loaded
    }
}

extension YouTubeMusicPlaybackSessionPolicy {
    public static func rejectedTransitionRestoration(
        previousPhase: YouTubeMusicPlaybackPhase,
        playerFinished: Bool,
        playerFailed: Bool,
        isCurrentPlayer: Bool,
        isTokenAccepted: Bool
    ) -> YouTubeMusicPlaybackRestoration {
        guard isCurrentPlayer, isTokenAccepted else { return .ignore }
        if playerFailed { return .failed }

        switch previousPhase {
        case .ended:
            return playerFinished ? .ended : .loaded
        case .loaded:
            return playerFinished ? .ended : .loaded
        case .failed:
            return playerFinished ? .ended : .loaded
        case .loading, .idle:
            return playerFinished ? .ended : .loaded
        }
    }
}
