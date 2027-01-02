import AetherEngineFeatures
import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@MainActor
private final class ResolvedMusicPlayRequest {
    var request: PlayRequest?
}

@MainActor
private struct MusicStartupBaseline {
    let queueState: YouTubeMusicQueueState
    let writeGeneration: UInt64
    let wasLoaded: Bool
    let model: PlayerModel?
    let requestID: UUID?
    let phase: MusicPlaybackSession.Phase
    let lastRequest: PlayRequest?
    let retryItem: Item?
    let retryTransitionKind: YouTubeMusicQueueTransitionKind?
    let pendingItem: Item?
    let failureMessage: String?
    let failureKind: YouTubeMusicPlaybackFailureKind?
}

extension MusicPlaybackSession {
    func start(
        _ originalRequest: PlayRequest,
        session: Session,
        prefs: Preferences
    ) async -> PlayerModel? {
        guard originalRequest.isMusicPlayback else { return nil }
        cancelRadioReload()
        let baseline = MusicStartupBaseline(
            queueState: center.musicQueueState,
            writeGeneration: center.snapshotWriteGeneration,
            wasLoaded: center.isLoaded,
            model: model,
            requestID: model?.request.id,
            phase: phase,
            lastRequest: lastRequest,
            retryItem: retryItem,
            retryTransitionKind: retryTransitionKind,
            pendingItem: pendingItem,
            failureMessage: failureMessage,
            failureKind: failureKind
        )
        let token = beginOperation()
        phase = .loading
        pendingItem = originalRequest.item
        failureMessage = nil
        failureKind = nil
        retryItem = nil
        lastRequest = originalRequest
        let task = Task { @MainActor [weak self] in
            _ = await self?.performStart(
                originalRequest,
                baseline: baseline,
                session: session,
                prefs: prefs,
                token: token
            )
        }
        operationTask = task
        await task.value
        guard accepts(token) else { return nil }
        return model
    }
    func play(
        _ item: Item,
        expecting requestID: UUID,
        kind: YouTubeMusicQueueTransitionKind = .next,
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
        let previousPhase = phase
        cancelRadioReload()
        let token = beginOperation()
        phase = .loading
        pendingItem = item
        failureMessage = nil
        failureKind = nil
        retryItem = item
        retryTransitionKind = kind
        let task = Task { @MainActor [weak self] in
            _ = await self?.performPlay(
                item,
                from: model,
                kind: kind,
                previousPhase: previousPhase,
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
        kind: YouTubeMusicQueueTransitionKind,
        previousPhase: MusicPlaybackSession.Phase,
        session: Session,
        prefs: Preferences,
        token: UInt64
    ) async {
        let sourceRequestID = current.request.id
        let sourceQueueEntryID = MusicItemBridge.queueIdentity(for: current.request.item)
        guard let target = next.musicSong else {
            restoreAfterRejectedTransition(
                token: token,
                model: current,
                previousPhase: previousPhase,
                sourceRequestID: sourceRequestID
            )
            return
        }
        let targetQueueEntryID = target.queueEntryID
        let initial = center.musicQueueState
        let intention = YouTubeMusicQueueTransitionIntention(
            kind: kind,
            sourceQueueEntryID: sourceQueueEntryID,
            target: target,
            historyLimit: max(1, prefs.youtubeMusicMaxHistory)
        )
        let resolved = ResolvedMusicPlayRequest()

        func isCurrentOperation() -> Bool {
            guard model === current, current.request.id == sourceRequestID else { return false }
            return accepts(token)
        }

        func resolve() async -> Bool {
            if let prefetched = await nextItemPrefetcher.take(
                item: next,
                activeRequestID: sourceRequestID
            ) {
                resolved.request = prefetched
            } else {
                resolved.request = await YouTubeItemBridge.makePlayRequest(
                    for: next,
                    startMs: nil,
                    queue: []
                )
            }
            return resolved.request != nil
        }

        func loadLatest() async -> YouTubeMusicQueueState? {
            await center.load()
            return center.musicQueueState
        }

        func commitTransition(_ value: YouTubeMusicQueueTransitionCommit) -> Bool {
            guard isCurrentOperation(),
                  center.isLoaded,
                  center.musicQueueState == value.latest,
                  let targetSong = value.queue.current,
                  targetSong.queueEntryID == targetQueueEntryID,
                  var request = resolved.request,
                  request.item.musicSong == targetSong else { return false }

            request.queue = MusicItemBridge.items(for: value.queue.upNext)
            request.youTubeQueueHistory = MusicItemBridge.items(for: value.queue.history)
            request.rememberYouTubeRecent = current.request.rememberYouTubeRecent
            request.recordYouTubeHistory = current.request.recordYouTubeHistory
            request.musicOriginalQueueIDs = value.queue.originalQueueIDs
            request.radio = current.request.radio
            guard let queue = MusicItemBridge.queueSnapshot(
                current: request.item,
                upNext: request.queue,
                history: request.youTubeQueueHistory,
                originalQueueIDs: request.musicOriginalQueueIDs
            ) else { return false }
            let reconciled = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(queue)
            request.musicOriginalQueueIDs = reconciled.originalQueueIDs
            return commitStart(
                request,
                session: session,
                prefs: prefs,
                token: token,
                queueOverride: reconciled
            )
        }

        let outcome = await queueTransitionCoordinator.performTransition(
            initial: initial,
            intention: intention,
            resolve: resolve,
            isCurrent: isCurrentOperation,
            loadLatest: loadLatest,
            commit: commitTransition
        )
        switch outcome {
        case .committed:
            break
        case .resolutionFailed:
            fail(token, message: L("This YouTube video didn't play."))
        case .cancelled, .targetMissing, .incompatibleTarget, .invalidQueue, .commitRejected:
            restoreAfterRejectedTransition(
                token: token,
                model: current,
                previousPhase: previousPhase,
                sourceRequestID: sourceRequestID
            )
        }
    }

    private func restoreAfterRejectedTransition(
        token: UInt64,
        model: PlayerModel,
        previousPhase: MusicPlaybackSession.Phase,
        sourceRequestID: UUID
    ) {
        guard accepts(token),
              self.model === model,
              model.request.id == sourceRequestID,
              phase == .loading else { return }
        guard center.isLoaded else {
            fail(token, message: L("The player couldn't start."))
            return
        }
        apply(queue: center.musicQueue)
        let restoration = YouTubeMusicPlaybackSessionPolicy.rejectedTransitionRestoration(
            previousPhase: previousPhase,
            playerFinished: model.finished,
            playerFailed: model.failure != nil,
            isCurrentPlayer: self.model === model && model.request.id == sourceRequestID,
            isTokenAccepted: accepts(token)
        )
        switch restoration {
        case .ignore:
            return
        case .loaded:
            phase = .loaded
            failureMessage = nil
            failureKind = nil
        case .ended:
            phase = .ended
            failureMessage = nil
            failureKind = nil
        case .failed:
            phase = .failed
            failureMessage = model.failure
            failureKind = .current
        }
        pendingItem = nil
        retryItem = nil
        if restoration.allowsPrefetch {
            prefetchNext(after: model.request)
        } else {
            nextItemPrefetcher.cancel()
        }
    }

    private func performStart(
        _ originalRequest: PlayRequest,
        baseline: MusicStartupBaseline,
        session: Session,
        prefs: Preferences,
        token: UInt64
    ) async {
        let sourceModel = baseline.model
        let sourceRequestID = baseline.requestID

        func isCurrentOperation() -> Bool {
            guard accepts(token) else { return false }
            if let sourceModel {
                return model === sourceModel && sourceModel.request.id == sourceRequestID
            }
            return model == nil
        }

        let loaded = await center.loadState()
        guard isCurrentOperation() else { return }
        guard let loaded else {
            fail(token, message: L("The player couldn't start."))
            return
        }
        let initial = YouTubeMusicQueueStartupPolicy.selectInitialState(
            baseline: baseline.queueState,
            baselineWriteGeneration: baseline.writeGeneration,
            baselineWasLoaded: baseline.wasLoaded,
            loaded: loaded,
            currentWriteGeneration: center.snapshotWriteGeneration
        )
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
        request.youTubeQueueHistory = Array(
            request.youTubeQueueHistory.prefix(max(1, prefs.youtubeMusicMaxHistory))
        )
        guard let requested = MusicItemBridge.queueSnapshot(
            current: request.item,
            upNext: request.queue,
            history: request.youTubeQueueHistory,
            originalQueueIDs: request.musicOriginalQueueIDs
        ) else {
            fail(token, message: L("The player couldn't start."))
            return
        }
        guard isCurrentOperation() else { return }
        pendingItem = request.item
        lastRequest = request
        let resolved = ResolvedMusicPlayRequest()
        resolved.request = request

        func publish(_ publication: YouTubeMusicQueueStartupPublication) -> Bool {
            guard isCurrentOperation(),
                  center.isLoaded,
                  center.musicQueueState.snapshot == publication.queue,
                  center.musicQueueState.revision == publication.revision,
                  let currentSong = publication.queue.current,
                  var request = resolved.request,
                  request.item.musicSong == currentSong else { return false }
            request.queue = MusicItemBridge.items(for: publication.queue.upNext)
            request.youTubeQueueHistory = MusicItemBridge.items(for: publication.queue.history)
            request.musicOriginalQueueIDs = publication.queue.originalQueueIDs
            guard let publishedQueue = MusicItemBridge.queueSnapshot(
                current: request.item,
                upNext: request.queue,
                history: request.youTubeQueueHistory,
                originalQueueIDs: request.musicOriginalQueueIDs
            ), publishedQueue == publication.queue else { return false }
            resolved.request = request
            return commitStart(
                request,
                session: session,
                prefs: prefs,
                token: token,
                queueOverride: publication.queue,
                shouldSaveQueue: false
            )
        }

        func loadLatest() async -> YouTubeMusicQueueState? {
            await center.loadState()
        }

        func commit(_ intention: YouTubeMusicQueueStartupIntention) async -> YouTubeMusicQueueStartupSaveResult {
            await center.commitStartup(
                intention,
                isCurrent: isCurrentOperation,
                publish: publish
            ).value
        }

        let outcome = await YouTubeMusicQueueStartupCoordinator().performStartup(
            initial: initial,
            requested: requested,
            historyLimit: max(1, prefs.youtubeMusicMaxHistory),
            isCurrent: isCurrentOperation,
            loadLatest: loadLatest,
            commit: commit
        )
        switch outcome {
        case .committed(_), .cancelled:
            break
        case .loadFailed, .persistenceFailed:
            fail(token, message: L("The player couldn't start."))
        case .publicationFailed:
            if phase == .loading {
                fail(token, message: L("The player couldn't start."))
            }
        case .rejected(_), .commitRejected:
            restoreAfterRejectedStart(token: token, baseline: baseline)
        }
    }

    private func restoreAfterRejectedStart(
        token: UInt64,
        baseline: MusicStartupBaseline
    ) {
        guard accepts(token), phase == .loading else { return }
        if let sourceModel = baseline.model {
            guard model === sourceModel, sourceModel.request.id == baseline.requestID else { return }
        } else {
            guard model == nil else { return }
        }
        pendingItem = baseline.pendingItem
        retryItem = baseline.retryItem
        retryTransitionKind = baseline.retryTransitionKind
        failureMessage = baseline.failureMessage
        failureKind = baseline.failureKind
        lastRequest = model?.request ?? baseline.lastRequest
        phase = YouTubeMusicQueueStartupPolicy.restoredPhase(
            previousPhase: baseline.phase,
            modelExists: model != nil
        )
    }

    @discardableResult
    private func commitStart(
        _ originalRequest: PlayRequest,
        session: Session,
        prefs: Preferences,
        token: UInt64,
        queueOverride: YouTubeMusicQueueSnapshot? = nil,
        shouldSaveQueue: Bool = true
    ) -> Bool {
        var request = originalRequest
        guard center.isLoaded else {
            fail(token, message: L("The player couldn't start."))
            return false
        }
        request.youTubeQueueHistory = Array(
            request.youTubeQueueHistory.prefix(max(1, prefs.youtubeMusicMaxHistory))
        )
        let queue: YouTubeMusicQueueSnapshot?
        if var adjusted = queueOverride {
            if shouldSaveQueue {
                adjusted.history = Array(
                    adjusted.history.prefix(max(1, prefs.youtubeMusicMaxHistory))
                )
                adjusted = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(adjusted)
            }
            request.musicOriginalQueueIDs = adjusted.originalQueueIDs
            queue = adjusted
        } else {
            queue = MusicItemBridge.queueSnapshot(
                current: request.item,
                upNext: request.queue,
                history: request.youTubeQueueHistory,
                originalQueueIDs: request.musicOriginalQueueIDs
            )
        }
        if let queue, shouldSaveQueue {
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
            return false
        }
        guard accepts(token) else { return false }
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
                autoplay: YouTubeMusicRadioPolicy.shouldAutomaticallyAdvance(
                    isRadio: player.request.radio != nil,
                    globalAutoplay: prefs.youtubeMusicAutoplayNext
                )
            )
            if action == .stop, player.request.radio != nil {
                Task { @MainActor in
                    await self.advanceFinishedRadio(player: player, session: session, prefs: prefs)
                }
                return
            }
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
        reloadRadioIfNeeded(after: player, session: session, prefs: prefs)
        return true
    }

    func prefetchNext(after request: PlayRequest) {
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

    func retryCurrentModel(_ model: PlayerModel) async {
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

    func finishPlayback() {
        pendingItem = nil
        failureMessage = nil
        failureKind = nil
        phase = .ended
    }

    func fail(_ token: UInt64, message: String) {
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
