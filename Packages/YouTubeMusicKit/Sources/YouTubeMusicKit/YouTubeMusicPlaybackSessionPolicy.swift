import Foundation
import YouTubeKit

public enum YouTubeMusicPlaybackTransition: Equatable, Sendable {
    case reuseActiveSession
    case startNewSession
    case stopActiveSession

    public var requiresPlaybackLoad: Bool {
        self == .startNewSession
    }
}

public enum YouTubeMusicQueueUpdateAction: Equatable, Sendable {
    case updateActiveQueue
    case stopActiveSession
    case ignoreMismatchedSession
}

public enum YouTubeMusicRetryAction: Equatable, Sendable {
    case retryCurrentModel
    case retryQueuedItem
    case restartLastRequest
    case none
}

public enum YouTubeMusicPlaybackFailureKind: Equatable, Sendable {
    case current
    case next
    case startup
    case radio
}

public enum YouTubeMusicPlaybackSessionPolicy: Sendable {
    public static func presentation(
        requestIsMusic: Bool,
        requestID: UUID,
        activeRequestID: UUID?
    ) -> YouTubeMusicPlaybackTransition {
        guard let activeRequestID else { return .startNewSession }
        guard requestIsMusic else { return .stopActiveSession }
        return requestID == activeRequestID ? .reuseActiveSession : .startNewSession
    }

    public static func queueUpdate(
        currentQueueEntryID: String?,
        queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueUpdateAction {
        guard let currentQueueEntryID else { return .ignoreMismatchedSession }
        guard let queueCurrent = queue.current else { return .stopActiveSession }
        return queueCurrent.queueEntryID == currentQueueEntryID ? .updateActiveQueue : .ignoreMismatchedSession
    }

    public static func acceptsCommand(
        requestID: UUID,
        activeRequestID: UUID?,
        token: UInt64,
        generation: YouTubeMusicQueueGeneration,
        isCancelled: Bool
    ) -> Bool {
        guard requestID == activeRequestID else { return false }
        return generation.accepts(token, isCancelled: isCancelled)
    }

    public static func retryAction(
        modelExists: Bool,
        modelFailed: Bool,
        retryItemExists: Bool,
        lastRequestExists: Bool
    ) -> YouTubeMusicRetryAction {
        if modelExists && modelFailed { return .retryCurrentModel }
        if modelExists && retryItemExists { return .retryQueuedItem }
        if modelExists { return .retryCurrentModel }
        if lastRequestExists { return .restartLastRequest }
        return .none
    }

    public static func failureKind(
        modelExists: Bool,
        modelFailed: Bool,
        retryItemExists: Bool
    ) -> YouTubeMusicPlaybackFailureKind {
        if modelExists && !modelFailed && retryItemExists { return .next }
        if modelExists { return .current }
        return .startup
    }

    public static func shouldHandlePlayPauseLocally(
        engineOwnsAudioNowPlaying: Bool
    ) -> Bool {
        !engineOwnsAudioNowPlaying
    }

    public static func shouldShowMiniPlayer(
        hasActiveSession: Bool,
        isFullScreenPresented: Bool
    ) -> Bool {
        hasActiveSession && !isFullScreenPresented
    }

    public static func shouldRestoreMiniPlayerFocus(
        hasActiveSession: Bool,
        originWasMiniPlayer: Bool
    ) -> Bool {
        hasActiveSession && originWasMiniPlayer
    }

    public static func shouldRestoreNowPlayingFocus(
        isInitialFocusPending: Bool,
        focusIsMissing: Bool,
        isChooserPresented: Bool
    ) -> Bool {
        !isChooserPresented && (isInitialFocusPending || focusIsMissing)
    }
}
