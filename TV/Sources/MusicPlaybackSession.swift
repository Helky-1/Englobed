import AetherEngineFeatures
import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class MusicPlaybackSession {
    typealias Phase = YouTubeMusicPlaybackPhase

    let center: YouTubeLocalDataCenter
    var operationTask: Task<Void, Never>?
    var operationGeneration = YouTubeMusicQueueGeneration()
    var currentToken: UInt64 = 0
    var lastRequest: PlayRequest?
    var retryItem: Item?
    var retryTransitionKind: YouTubeMusicQueueTransitionKind?
    private let sleepTimer = MusicSleepTimerController()
    let nextItemPrefetcher = MusicNextItemPrefetcher()
    let queueTransitionCoordinator = YouTubeMusicQueueTransitionCoordinator()
    let radioClient: YouTubeMusicClient
    var radioTask: Task<Void, Never>?
    var radioGeneration: UInt64 = 0
    var radioFailedToken: String?

    var model: PlayerModel?
    var phase: Phase = .idle
    var pendingItem: Item?
    var failureMessage: String?
    var failureKind: YouTubeMusicPlaybackFailureKind?
    private(set) var isFullScreenPresented = false

    init(
        center: YouTubeLocalDataCenter = .shared,
        radioClient: YouTubeMusicClient = YouTubeMusicClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider,
            configurationStore: YouTubeMusicConfigurationStore()
        )
    ) {
        self.center = center
        self.radioClient = radioClient
        sleepTimer.onFire = { [weak self] in
            self?.pauseForSleepTimer()
        }
    }

    var nextItem: Item? {
        model?.request.queue.first { $0.playable && $0.locationType != "Virtual" }
    }

    var previousItem: Item? {
        model?.request.youTubeQueueHistory.first { $0.playable && $0.locationType != "Virtual" }
    }

    var shuffleEnabled: Bool {
        center.settings.youtubeMusicShuffle
    }

    var repeatMode: YouTubeMusicRepeatMode {
        center.settings.youtubeMusicRepeat
    }

    var sleepTimerMinutes: Int? {
        sleepTimer.minutes
    }

    var sleepTimerRemainingSeconds: TimeInterval {
        sleepTimer.remainingSeconds
    }

    func setFullScreenPresented(_ presented: Bool) {
        isFullScreenPresented = presented
    }

    func prepare(for request: PlayRequest) {
        let transition = YouTubeMusicPlaybackSessionPolicy.presentation(
            requestIsMusic: request.isMusicPlayback,
            requestID: request.id,
            activeRequestID: model?.request.id
        )
        if transition == .stopActiveSession {
            stop()
        }
    }

    func next(session: Session, prefs: Preferences) {
        guard let nextItem, let requestID = model?.request.id else { return }
        play(nextItem, expecting: requestID, kind: .next, session: session, prefs: prefs)
    }

    func previous(session: Session, prefs: Preferences) {
        guard let previousItem, let requestID = model?.request.id else { return }
        play(previousItem, expecting: requestID, kind: .previous, session: session, prefs: prefs)
    }

    func handle(_ notification: Notification, session: Session, prefs: Preferences) {
        guard notification.name == YouTubeQueueCommand.musicNotification else { return }
        guard let item = YouTubeQueueCommand.item(from: notification) else {
            AppLog.warn("youtube-music", "queue command rejected: invalidTarget")
            return
        }
        let queue = model.flatMap { player in
            MusicItemBridge.queueSnapshot(
                current: player.request.item,
                upNext: player.request.queue,
                history: player.request.youTubeQueueHistory,
                originalQueueIDs: player.request.musicOriginalQueueIDs
            )
        }
        let decision = YouTubeMusicQueueCommandPolicy.decide(
            kind: YouTubeQueueCommand.kind(from: notification),
            requestID: notification.object as? UUID,
            activeRequestID: model?.request.id,
            targetQueueEntryID: item.musicSong?.queueEntryID,
            queue: queue
        )
        switch decision {
        case let .accept(kind, requestID):
            play(item, expecting: requestID, kind: kind, session: session, prefs: prefs)
        case let .reject(reason):
            AppLog.warn("youtube-music", "queue command rejected: \(reason)")
        }
    }

    func togglePause() {
        guard let model, phase != .ended else { return }
        model.togglePause()
    }

    func pauseForBackground(isMusicPlayback: Bool, isEnabled: Bool, isBackgrounded: Bool) {
        guard let model,
              YouTubeMusicPlaybackPolicy.shouldPauseForBackground(
                  isMusicPlayback: isMusicPlayback,
                  isEnabled: isEnabled,
                  isBackgrounded: isBackgrounded
              ) else { return }
        model.emitProgress(immediate: true)
        model.engine.pause()
        model.setPaused(true)
    }

    func toggleShuffle() async {
        await center.load()
        let enabled = !center.settings.youtubeMusicShuffle
        let write = center.update { snapshot in
            snapshot.settings.youtubeMusicShuffle = enabled
            snapshot.musicQueue = YouTubeMusicQueuePolicy.applyingShuffle(
                enabled,
                to: snapshot.musicQueue
            )
        }
        await write.value
        apply(queue: center.musicQueue)
    }

    func cycleRepeat() async {
        let write = center.updateSettings { settings in
            settings.youtubeMusicRepeat = YouTubeMusicQueuePolicy.nextRepeatMode(settings.youtubeMusicRepeat)
        }
        await write.value
    }

    func enqueue(_ song: MusicSong, insertion: YouTubeQueueInsertion) async -> Bool {
        await center.load()
        guard center.isLoaded else { return false }
        let write = center.update { snapshot in
            snapshot.musicQueue = YouTubeMusicQueueEditor.adding(
                song,
                insertion: insertion,
                to: snapshot.musicQueue
            )
        }
        await write.value
        guard !center.lastOperationFailed else { return false }
        apply(queue: center.musicQueue)
        return true
    }

    func selectPlaybackRate(_ rate: Double) {
        guard YouTubeLocalSettings.supportedMusicPlaybackRates.contains(rate) else { return }
        model?.selectMusicPlaybackRate(rate)
        center.updateSettings { $0.youtubeMusicPlaybackRate = rate }
    }

    func startSleepTimer(minutes: Int?) {
        sleepTimer.start(minutes: minutes)
    }

    private func pauseForSleepTimer() {
        guard let model else { return }
        model.emitProgress(immediate: true)
        model.engine.pause()
        model.setPaused(true)
    }

    func replay(session: Session, prefs: Preferences) async {
        guard var request = model?.request else { return }
        request.startMs = 0
        await start(request, session: session, prefs: prefs)
    }

    func restartQueue(session: Session, prefs: Preferences) async {
        guard let current = model?.request else { return }
        let items = Array(current.youTubeQueueHistory.reversed()) + [current.item] + current.queue
        guard let first = items.first else {
            await replay(session: session, prefs: prefs)
            return
        }
        guard var request = await YouTubeItemBridge.makePlayRequest(
            for: first,
            startMs: 0,
            queue: Array(items.dropFirst())
        ) else {
            fail(currentToken, message: L("This YouTube video didn't play."))
            return
        }
        request.youTubeQueueHistory = []
        request.rememberYouTubeRecent = current.rememberYouTubeRecent
        request.recordYouTubeHistory = current.recordYouTubeHistory
        request.musicOriginalQueueIDs = current.musicOriginalQueueIDs
        await start(request, session: session, prefs: prefs)
    }

    func retry(session: Session, prefs: Preferences) async {
        if failureKind == .radio, let player = model {
            radioFailedToken = nil
            failureMessage = nil
            failureKind = nil
            if phase == .ended {
                await advanceFinishedRadio(player: player, session: session, prefs: prefs)
            } else {
                reloadRadioIfNeeded(after: player, session: session, prefs: prefs)
            }
            return
        }
        let action = YouTubeMusicPlaybackSessionPolicy.retryAction(
            modelExists: model != nil,
            modelFailed: model?.failure != nil,
            retryItemExists: retryItem != nil,
            lastRequestExists: lastRequest != nil
        )
        switch action {
        case .retryCurrentModel:
            guard let model else { return }
            await retryCurrentModel(model)
        case .retryQueuedItem:
            guard let retryItem,
                  let kind = retryTransitionKind,
                  let requestID = model?.request.id else { return }
            play(retryItem, expecting: requestID, kind: kind, session: session, prefs: prefs)
        case .restartLastRequest:
            guard let lastRequest else { return }
            await start(lastRequest, session: session, prefs: prefs)
        case .none:
            break
        }
    }

    func apply(queue: YouTubeMusicQueueSnapshot) {
        guard let model else { return }
        if let activeQueue = MusicItemBridge.queueSnapshot(
            current: model.request.item,
            upNext: model.request.queue,
            history: model.request.youTubeQueueHistory,
            originalQueueIDs: model.request.musicOriginalQueueIDs
        ), activeQueue == queue {
            prefetchNext(after: model.request)
            return
        }
        let action = YouTubeMusicPlaybackSessionPolicy.queueUpdate(
            currentQueueEntryID: model.request.item.musicSong?.queueEntryID,
            queue: queue
        )
        switch action {
        case .updateActiveQueue:
            model.request.queue = MusicItemBridge.items(for: queue.upNext)
            model.request.youTubeQueueHistory = MusicItemBridge.items(for: queue.history)
            model.request.musicOriginalQueueIDs = queue.originalQueueIDs
            model.nextEpisode = nextItem
            lastRequest = model.request
            MusicNowPlaying.updateCommands(engine: model.engine, request: model.request)
            prefetchNext(after: model.request)
        case .stopActiveSession:
            stop()
        case .ignoreMismatchedSession:
            break
        }
    }

    func stop() {
        cancelRadioReload()
        currentToken = operationGeneration.next()
        operationTask?.cancel()
        operationTask = nil
        sleepTimer.cancel()
        nextItemPrefetcher.cancel()
        model?.stop()
        model = nil
        lastRequest = nil
        retryItem = nil
        pendingItem = nil
        failureMessage = nil
        failureKind = nil
        phase = .idle
    }

    func beginOperation() -> UInt64 {
        operationTask?.cancel()
        currentToken = operationGeneration.next()
        return currentToken
    }

    func accepts(_ token: UInt64) -> Bool {
        operationGeneration.accepts(token, isCancelled: Task.isCancelled)
    }

}
