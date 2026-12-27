import AetherEngineFeatures
import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

extension MusicPlaybackSession {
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
        cancelRadioReload()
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
    func play(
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
        request.radio = current.request.radio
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
