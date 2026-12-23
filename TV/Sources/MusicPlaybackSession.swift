import AetherEngineFeatures
import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class MusicPlaybackSession {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case ended
        case failed
    }

    private let center: YouTubeLocalDataCenter
    private var operationTask: Task<Void, Never>?
    private var operationGeneration = YouTubeMusicQueueGeneration()
    private var currentToken: UInt64 = 0
    private var lastRequest: PlayRequest?
    private var retryItem: Item?
    private let sleepTimer = MusicSleepTimerController()
    private let nextItemPrefetcher = MusicNextItemPrefetcher()

    private(set) var model: PlayerModel?
    private(set) var phase: Phase = .idle
    private(set) var pendingItem: Item?
    private(set) var failureMessage: String?
    private(set) var failureKind: YouTubeMusicPlaybackFailureKind?
    private(set) var isFullScreenPresented = false

    init(center: YouTubeLocalDataCenter = .shared) {
        self.center = center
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

    func start(
        _ originalRequest: PlayRequest,
        session: Session,
        prefs: Preferences
    ) async -> PlayerModel? {
        guard originalRequest.isMusicPlayback else { return nil }
        await center.load()
        var request = originalRequest
        if request.musicOriginalQueueIDs == nil,
           let queue = MusicItemBridge.queueSnapshot(
               current: request.item,
               upNext: request.queue,
               history: request.youTubeQueueHistory
           ) {
            let adjusted = YouTubeMusicQueuePolicy.applyingShuffle(
                center.settings.youtubeMusicShuffle,
                to: queue
            )
            request.queue = MusicItemBridge.items(for: adjusted.upNext)
            request.youTubeQueueHistory = MusicItemBridge.items(for: adjusted.history)
            request.musicOriginalQueueIDs = adjusted.originalQueueIDs
        }
        let token = beginOperation()
        phase = .loading
        pendingItem = request.item
        failureMessage = nil
        failureKind = nil
        retryItem = nil
        lastRequest = request
        let task = Task { @MainActor [weak self] in
            _ = await self?.performStart(request, session: session, prefs: prefs, token: token)
        }
        operationTask = task
        await task.value
        guard accepts(token) else { return nil }
        return model
    }

    func next(session: Session, prefs: Preferences) {
        guard let nextItem, let requestID = model?.request.id else { return }
        play(nextItem, expecting: requestID, session: session, prefs: prefs)
    }

    func previous(session: Session, prefs: Preferences) {
        guard let previousItem, let requestID = model?.request.id else { return }
        play(previousItem, expecting: requestID, session: session, prefs: prefs)
    }

    func handle(_ notification: Notification, session: Session, prefs: Preferences) {
        guard let requestID = notification.object as? UUID,
              let item = YouTubeQueueCommand.item(from: notification) else { return }
        play(item, expecting: requestID, session: session, prefs: prefs)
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
            guard let retryItem, let requestID = model?.request.id else { return }
            play(retryItem, expecting: requestID, session: session, prefs: prefs)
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

    private func beginOperation() -> UInt64 {
        operationTask?.cancel()
        currentToken = operationGeneration.next()
        return currentToken
    }

    private func accepts(_ token: UInt64) -> Bool {
        operationGeneration.accepts(token, isCancelled: Task.isCancelled)
    }

    private func play(
        _ item: Item,
        expecting requestID: UUID,
        session: Session,
        prefs: Preferences
    ) {
        guard let model,
              YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
                  requestID: requestID,
                  activeRequestID: model.request.id,
                  token: currentToken,
                  generation: operationGeneration,
                  isCancelled: false
              ) else { return }
        let token = beginOperation()
        phase = .loading
        pendingItem = item
        failureMessage = nil
        failureKind = nil
        retryItem = item
        let task = Task { @MainActor [weak self] in
            _ = await self?.performPlay(
                item,
                from: model,
                session: session,
                prefs: prefs,
                token: token
            )
        }
        operationTask = task
    }

    private func performPlay(
        _ next: Item,
        from current: PlayerModel,
        session: Session,
        prefs: Preferences,
        token: UInt64
    ) async {
        let transition = YouTubeQueuePolicy.transition(
            currentID: MusicItemBridge.queueIdentity(for: current.request.item),
            queueIDs: current.request.queue.map { MusicItemBridge.queueIdentity(for: $0) },
            historyIDs: current.request.youTubeQueueHistory.map { MusicItemBridge.queueIdentity(for: $0) },
            nextID: MusicItemBridge.queueIdentity(for: next),
            historyLimit: max(1, prefs.youtubeMusicMaxHistory)
        )
        guard let transition, accepts(token), model === current else { return }
        var itemsByID: [String: Item] = [:]
        for item in [current.request.item] + current.request.queue + current.request.youTubeQueueHistory {
            itemsByID[MusicItemBridge.queueIdentity(for: item)] = item
        }
        itemsByID[MusicItemBridge.queueIdentity(for: next)] = next
        let rest = transition.queueIDs.compactMap { itemsByID[$0] }
        let history = transition.historyIDs.compactMap { itemsByID[$0] }
        let resolved: PlayRequest?
        if let prefetched = await nextItemPrefetcher.take(item: next, activeRequestID: current.request.id) {
            var request = prefetched
            request.queue = rest
            resolved = request
        } else {
            resolved = await YouTubeItemBridge.makePlayRequest(for: next, startMs: nil, queue: rest)
        }
        guard accepts(token), model === current else { return }
        guard var request = resolved else {
            fail(token, message: L("This YouTube video didn't play."))
            return
        }
        request.youTubeQueueHistory = history
        request.rememberYouTubeRecent = current.request.rememberYouTubeRecent
        request.recordYouTubeHistory = current.request.recordYouTubeHistory
        request.musicOriginalQueueIDs = current.request.musicOriginalQueueIDs
        await performStart(request, session: session, prefs: prefs, token: token)
    }

    private func performStart(
        _ originalRequest: PlayRequest,
        session: Session,
        prefs: Preferences,
        token: UInt64
    ) async {
        var request = originalRequest
        await center.load()
        guard accepts(token) else { return }
        guard center.isLoaded else {
            fail(token, message: L("The player couldn't start."))
            return
        }
        request.youTubeQueueHistory = Array(
            request.youTubeQueueHistory.prefix(max(1, prefs.youtubeMusicMaxHistory))
        )
        if let queue = MusicItemBridge.queueSnapshot(
            current: request.item,
            upNext: request.queue,
            history: request.youTubeQueueHistory,
            originalQueueIDs: request.musicOriginalQueueIDs
        ) {
            center.save(musicQueue: queue)
        }
        if request.usesYouTubeLocalActivity, request.startMs == nil,
           let videoID = request.resolvedYouTubeVideoID {
            request.startMs = YouTubeProgressStore.resumeMs(for: videoID)
        }
        TVPictureInPicture.shared.stop()
        let engine: AetherEngine
        do {
            engine = try SharedEngine.resolve()
        } catch {
            fail(token, message: L("The player couldn't start."))
            return
        }
        guard accepts(token) else { return }
        nextItemPrefetcher.cancel()
        model?.stop()
        model = nil

        let plan = LiveStartupPlan.make(
            isChannel: false,
            isTrailer: request.isTrailer,
            hasStremioAuth: session.authKey != nil,
            isYouTubeVideo: true,
            isMusicPlayback: true
        )
        let base = prefs.trackRules(audioLanguages: request.audioLanguages)
        let player = PlayerModel(
            request: request,
            engine: engine,
            tracks: base,
            baseTracks: base,
            remember: (prefs.rememberAudio, prefs.rememberSubtitles),
            audioShaping: prefs.audioShaping,
            audioDelay: Double(prefs.audioDelayMs) / 1000,
            liveDisplay: (prefs.liveMatchFrameRate, prefs.liveMatchDynamicRange),
            look: prefs.subtitleLook,
            speakers: prefs.speakers,
            animeUpscaling: false,
            animeUpscalingOverride: false,
            deinterlaceDecomb: false,
            rules: prefs.playerRules,
            nextPrompt: prefs.nextPrompt,
            nextLead: prefs.nextLead,
            musicLyricsEnabled: prefs.youtubeMusicLyrics,
            musicAutoplayEnabled: prefs.youtubeMusicAutoplayNext,
            musicPlaybackRate: prefs.youtubeMusicPlaybackRate,
            youTubeLiveCaptionsEnabled: prefs.youtubeLiveCaptions,
            youTubeCaptionLanguage: AppLanguage.current,
            youTubePreferences: prefs.youtubePlaybackPreferences,
            startupPlan: plan,
            iptvUserAgent: ""
        )
        player.scrubPreviews = prefs.seekPreviews
        player.onPlaybackStart = { [weak self, weak player] in
            guard let self, let player,
                  let metadata = YouTubeLocalItemBridge.metadata(for: player.request.item) else { return }
            self.center.recordPlayback(
                metadata: metadata,
                rememberRecent: player.request.rememberYouTubeRecent,
                recordHistory: player.request.recordYouTubeHistory
            )
        }
        player.onProgress = { [weak player] position, duration, immediate in
            guard let player, player.started,
                  let videoID = player.request.resolvedYouTubeVideoID else { return }
            YouTubeProgressStore.record(
                videoID: videoID,
                position: position,
                duration: duration,
                immediate: immediate
            )
        }
        player.onFinished = { [weak self, weak player] in
            guard let self, let player, self.model === player else { return }
            let action = YouTubeMusicQueuePolicy.repeatAction(
                mode: self.center.settings.youtubeMusicRepeat,
                hasNext: player.nextEpisode != nil,
                hasHistory: !player.request.youTubeQueueHistory.isEmpty,
                autoplay: prefs.youtubeMusicAutoplayNext
            )
            switch action {
            case .next:
                if let next = player.nextEpisode {
                    self.play(next, expecting: player.request.id, session: session, prefs: prefs)
                } else {
                    self.finishPlayback()
                }
            case .replayCurrent:
                Task { @MainActor in
                    await self.replay(session: session, prefs: prefs)
                }
            case .restartQueue:
                Task { @MainActor in
                    await self.restartQueue(session: session, prefs: prefs)
                }
            case .stop:
                self.finishPlayback()
            }
        }

        model = player
        lastRequest = request
        MusicNowPlaying.prepare(
            engine: engine,
            item: request.item,
            backgroundAudioEnabled: prefs.youtubeMusicBackgroundAudio
        )
        MusicNowPlaying.updateCommands(engine: engine, request: request)
        player.start()
        pendingItem = nil
        retryItem = nil
        if player.failure != nil {
            phase = .failed
            failureMessage = L("This YouTube video didn't play.")
            failureKind = .current
        } else {
            phase = .loaded
            failureMessage = nil
            failureKind = nil
        }
        prefetchNext(after: request)
    }

    private func prefetchNext(after request: PlayRequest) {
        guard phase == .loaded else {
            nextItemPrefetcher.cancel()
            return
        }
        let next = request.queue.first { $0.playable && $0.locationType != "Virtual" }
        nextItemPrefetcher.prefetch(
            item: next,
            activeRequestID: request.id,
            currentQueueEntryID: MusicItemBridge.queueIdentity(for: request.item),
            isEnabled: center.settings.youtubeMusicPrefetchNext
        )
    }

    private func retryCurrentModel(_ model: PlayerModel) async {
        let token = beginOperation()
        retryItem = nil
        phase = .loading
        failureMessage = nil
        failureKind = nil
        let task = Task { @MainActor [weak self] in
            _ = await self?.performRetry(model: model, token: token)
        }
        operationTask = task
        await task.value
    }

    private func performRetry(model: PlayerModel, token: UInt64) async {
        await model.retryPlayback()
        guard accepts(token), self.model === model else { return }
        pendingItem = nil
        if model.failure != nil {
            phase = .failed
            failureMessage = L("This YouTube video didn't play.")
            failureKind = .current
        } else {
            phase = .loaded
            failureMessage = nil
            failureKind = nil
        }
    }

    private func finishPlayback() {
        pendingItem = nil
        failureMessage = nil
        failureKind = nil
        phase = .ended
    }

    private func fail(_ token: UInt64, message: String) {
        guard accepts(token) else { return }
        pendingItem = nil
        phase = .failed
        failureMessage = message
        failureKind = YouTubeMusicPlaybackSessionPolicy.failureKind(
            modelExists: model != nil,
            modelFailed: model?.failure != nil,
            retryItemExists: retryItem != nil
        )
    }
}
