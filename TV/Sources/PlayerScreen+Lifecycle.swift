import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit
// MARK: - Lifecycle / zap

extension PlayerScreen {
    func start(_ originalRequest: PlayRequest) async {
        if originalRequest.isYouTubePlayback {
            await YouTubeLocalDataCenter.shared.load()
            guard YouTubeLocalDataCenter.shared.isLoaded else {
                let cause = YouTubeLocalDataCenter.shared.lastLoadError ?? L("Unknown")
                YouTubeDiagnosticsStore.shared.record(
                    stage: "playback.failure",
                    resolutionID: originalRequest.youtubeResolutionID,
                    videoID: originalRequest.resolvedYouTubeVideoID?.rawValue,
                    message: "stage=playerLocalData error=\(cause)"
                )
                startupFailure = L("The player couldn't start.")
                    + "\n" + L("Local data couldn't be loaded.")
                    + "\n" + L("Error: %@", cause)
                return
            }
        }
        var request = originalRequest
        if request.isMusicPlayback, request.musicOriginalQueueIDs == nil,
           let queue = MusicItemBridge.queueSnapshot(
               current: request.item,
               upNext: request.queue,
               history: request.youTubeQueueHistory
           ) {
            let adjusted = YouTubeMusicQueuePolicy.applyingShuffle(
                YouTubeLocalDataCenter.shared.settings.youtubeMusicShuffle,
                to: queue
            )
            request.queue = MusicItemBridge.items(for: adjusted.upNext)
            request.youTubeQueueHistory = MusicItemBridge.items(for: adjusted.history)
            request.musicOriginalQueueIDs = adjusted.originalQueueIDs
        }
        if request.isMusicPlayback {
            request.youTubeQueueHistory = Array(
                request.youTubeQueueHistory.prefix(max(1, prefs.youtubeMusicMaxHistory))
            )
            if let queue = MusicItemBridge.queueSnapshot(
                current: request.item,
                upNext: request.queue,
                history: request.youTubeQueueHistory,
                originalQueueIDs: request.musicOriginalQueueIDs
            ) {
                YouTubeLocalDataCenter.shared.save(musicQueue: queue)
            } else {
                AppLog.warn("youtube-data", "music queue not persisted: incomplete metadata")
            }
        }
        if request.usesYouTubeLocalActivity, request.startMs == nil, let videoID = request.resolvedYouTubeVideoID {
            request.startMs = YouTubeProgressStore.resumeMs(for: videoID)
        }
        // A title in Picture in Picture gives way to this one.
        TVPictureInPicture.shared.stop()
        startupFailure = nil
        model?.stop()
        model = nil
        let engine: AetherEngine
        let engineStartedAt = Date()
        do {
            engine = try SharedEngine.resolve()
            if request.isYouTubePlayback {
                YouTubeDiagnosticsStore.shared.record(
                    stage: "engine.start",
                    resolutionID: request.youtubeResolutionID,
                    videoID: request.resolvedYouTubeVideoID?.rawValue,
                    duration: Date().timeIntervalSince(engineStartedAt),
                    message: "sharedEngineResolved"
                )
            }
        } catch {
            let message = YouTubeDiagnosticsStore.redacted(String(describing: error))
            if request.isYouTubePlayback {
                YouTubeDiagnosticsStore.shared.record(
                    stage: "engine.failure",
                    resolutionID: request.youtubeResolutionID,
                    videoID: request.resolvedYouTubeVideoID?.rawValue,
                    duration: Date().timeIntervalSince(engineStartedAt),
                    message: message
                )
            }
            AppLog.warn("player", "engine start failed: \(message)")
            var failure = L("The player couldn't start.")
            if request.isYouTubePlayback {
                failure += "\n" + L("Error: %@", message)
            }
            startupFailure = failure
            if request.item.isChannel { dismissZapBanner(animated: false) }
            return
        }
        if Task.isCancelled { return }
        let plan = LiveStartupPlan.make(
            isChannel: request.item.isChannel,
            isTrailer: request.isTrailer,
            hasStremioAuth: session.authKey != nil,
            isYouTubeVideo: request.isYouTubePlayback,
            isMusicPlayback: request.isMusicPlayback
        )
        if plan.loadShowPicks {
            await ShowPicks.shared.load()
        }
        let base = prefs.trackRules(audioLanguages: request.audioLanguages)
        let tracks = request.isTrailer || request.item.isChannel || request.isYouTubePlayback
            ? base
            : ShowPicks.shared.rules(base, for: request.item, rememberAudio: prefs.rememberAudio, rememberSubtitles: prefs.rememberSubtitles)
        let player = PlayerModel(
            request: request,
            engine: engine,
            tracks: tracks,
            baseTracks: base,
            remember: (prefs.rememberAudio, prefs.rememberSubtitles),
            audioShaping: prefs.audioShaping,
            audioDelay: Double(prefs.audioDelayMs) / 1000,
            liveDisplay: (prefs.liveMatchFrameRate, prefs.liveMatchDynamicRange),
            look: prefs.subtitleLook,
            speakers: prefs.speakers,
            animeUpscaling: prefs.animeUpscaling,
            animeUpscalingOverride: prefs.animeUpscalingOverride(for: request.item),
            deinterlaceDecomb: prefs.flag("video.deinterlaceDecomb", false),
            rules: prefs.playerRules,
            nextPrompt: prefs.nextPrompt,
            nextLead: prefs.nextLead,
            musicLyricsEnabled: prefs.youtubeMusicLyrics,
            musicAutoplayEnabled: prefs.youtubeMusicAutoplayNext,
            sponsorBlockEnabled: prefs.youtubeSponsorBlock,
            musicPlaybackRate: prefs.youtubeMusicPlaybackRate,
            youTubeLiveCaptionsEnabled: prefs.youtubeLiveCaptions,
            youTubeCaptionLanguage: AppLanguage.current,
            youTubePreferences: prefs.youtubePlaybackPreferences,
            startupPlan: plan,
            iptvUserAgent: prefs.text("iptv.userAgent", "")
        )
        if request.usesYouTubeLocalActivity, let metadata = YouTubeLocalItemBridge.metadata(for: request.item) {
            player.onPlaybackStart = {
                _ = YouTubeLocalDataCenter.shared.recordPlayback(
                    metadata: metadata,
                    rememberRecent: request.rememberYouTubeRecent,
                    recordHistory: request.recordYouTubeHistory
                )
            }
        }
        player.scrubPreviews = prefs.seekPreviews
        if plan.loadEpisodeIDs {
            let item = request.item
            let library = session.services.library
            let markUnaired = prefs.markUnaired
            // Ids d’épisodes pour écrire `state.watched` (coches fiche série).
            let episodeIDs = await StremioLibraryBridge.episodeIDs(for: item, session: session)
            player.onProgress = { [weak player] position, duration, immediate in
                let seriesKey = item.isEpisode
                    ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
                    : item.stremioID
                let known = library.item(id: seriesKey)
                let row = StremioLibraryBridge.item(
                    from: item,
                    positionSeconds: position,
                    durationSeconds: duration,
                    existing: known,
                    episodeIDs: episodeIDs
                )
                if immediate {
                    // Sync mémoire/disque avant dismiss — sinon refresh fiche série lit l’ancienne bitfield.
                    library.commitProgressLocally(row)
                    player?.replaceProgressSync {
                        try? await library.push([row])
                    }
                } else {
                    player?.replaceProgressSync {
                        await library.recordProgress(item: row, debounce: true)
                    }
                }
            }
            player.resolveNextEpisode = { [session] in
                await stremioNextEpisode(after: item, session: session, markUnaired: markUnaired)
            }
        }
        if request.usesYouTubeLocalActivity, let videoID = request.resolvedYouTubeVideoID {
            player.onProgress = { [weak player] position, duration, immediate in
                guard player?.started == true else { return }
                YouTubeProgressStore.record(
                    videoID: videoID,
                    position: position,
                    duration: duration,
                    immediate: immediate
                )
            }
        }
        model = player
        startupFailure = nil
        zapAnchorId = request.item.isChannel ? request.item.id : nil
        MusicNowPlaying.prepare(
            engine: engine,
            item: request.item,
            backgroundAudioEnabled: prefs.youtubeMusicBackgroundAudio
        )
        MusicNowPlaying.updateCommands(engine: engine, request: request)
        player.start()
        // Sous-titres addons en arrière-plan après le démarrage (timeout 2,5 s / addon).
        subtitleTask?.cancel()
        if plan.loadStremioSubtitles {
            subtitleTask = Task { await loadStremioSubtitles(into: player, for: request.item) }
        } else {
            subtitleTask = nil
        }
    }

    func loadStremioSubtitles(into player: PlayerModel, for item: Item) async {
        let type = item.isEpisode ? "series" : item.stremioType
        let id = item.stremioID
        let subs = await session.services.subtitles.subtitles(
            type: type, id: id, addons: session.services.installed
        )
        player.addStremioSubtitles(subs)
    }

    /// Plays the next episode here, in the version that carries on from this one: the same binge
    /// group, else the only or first one where allowed. Without one, its versions are listed.
    func playOn(_ next: Item) async {
        guard finding == nil, let current = model else { return }
        // File YouTube Music : le titre suivant se résout par le même résolveur YouTube.
        if next.isYouTubeVideo {
            await playOnYouTube(next, from: current)
            return
        }
        await playOnStremio(next, from: current)
    }

    /// Titre suivant d'une file YouTube / YouTube Music : résolution InnerTube puis
    /// démarrage dans ce player, comme `playOnStremio` le fait pour les streams addon.
    func playOnYouTube(_ next: Item, from current: PlayerModel) async {
        finding = next
        defer { finding = nil }
        let transition = YouTubeQueuePolicy.transition(
            currentID: MusicItemBridge.queueIdentity(for: current.request.item),
            queueIDs: current.request.queue.map { MusicItemBridge.queueIdentity(for: $0) },
            historyIDs: current.request.youTubeQueueHistory.map { MusicItemBridge.queueIdentity(for: $0) },
            nextID: MusicItemBridge.queueIdentity(for: next),
            historyLimit: max(1, prefs.youtubeMusicMaxHistory)
        )
        guard let transition else { return }
        var itemsByID: [String: Item] = [:]
        for item in [current.request.item] + current.request.queue + current.request.youTubeQueueHistory {
            itemsByID[MusicItemBridge.queueIdentity(for: item)] = item
        }
        itemsByID[MusicItemBridge.queueIdentity(for: next)] = next
        let rest = transition.queueIDs.compactMap { itemsByID[$0] }
        let history = transition.historyIDs.compactMap { itemsByID[$0] }
        let resolved = await YouTubeItemBridge.makePlayRequest(for: next, startMs: nil, queue: rest)
        guard !Task.isCancelled else { return }
        guard var request = resolved else {
            finish()
            return
        }
        request.youTubeQueueHistory = history
        request.rememberYouTubeRecent = current.request.rememberYouTubeRecent
        request.recordYouTubeHistory = current.request.recordYouTubeHistory
        current.stop()
        await start(request)
    }

    /// Même logique bingeGroup / fallback, avec les streams des addons Stremio.
    func playOnStremio(_ next: Item, from current: PlayerModel) async {
        finding = next
        defer { finding = nil }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        let type = next.isEpisode ? "series" : next.stremioType
        let id = next.stremioID
        let options = await session.services.streams.collect(
            type: type, id: id, addons: session.services.installed
        ).filter(\.isPlayableOnTV).sortedForTriage()
        let sources = options.map { $0.asMediaSource() }
        let group = current.request.source.extra?.bingeGroup
        let carried = group.flatMap { group in sources.first { $0.extra?.bingeGroup == group } }
            ?? (sources.count == 1 || prefs.nextFallbackFirst ? sources.first : nil)
        guard let source = carried,
              let option = options.first(where: { $0.id == source.ownId }) else {
            listVersions(next)
            finish()
            return
        }
        let startMs = next.userData?.played == true ? nil : next.resumeMs
        let rest = Array(current.request.queue.drop { $0.id != next.id }.dropFirst())
        let request = await option.makePlayRequest(for: next, startMs: startMs, queue: rest)
        guard !Task.isCancelled else { return }
        guard let request else {
            listVersions(next)
            finish()
            return
        }
        LastVersions.set(next.id, request.source)
        current.stop()
        await start(request)
    }

    func finish() {
        subtitleTask?.cancel()
        subtitleTask = nil
        cancelZapWork()
        if let model {
            model.stop()
        } else if request.item.isChannel || zapAnchorId != nil {
            // Échec avant PlayerModel : le créneau anti-ban reste ouvert jusqu’ici.
            IPTVStore.shared.endPlayback()
        }
        close()
    }

    /// Suivant / précédent sur la liste de travail bornée (catégorie / récents / fenêtre).
    /// Debounce 400 ms : seules les presses pendant l’attente mettent à jour la cible ;
    /// le flux courant n’est fermé qu’au commit (puis ouverture du suivant).
    func changeChannel(_ step: Int) async {
        // Recherche d’épisode : ne pas zap. Un commit chaîne en cours, lui, est remplaçable.
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let next = IPTVStore.shared.zap(from: fromId, step: step) else { return }
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Dernière chaîne de `ZapHistory`, même debounce 400 ms que Haut/Bas (un seul créneau).
    func zapPreviousChannel() {
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let previousId = ZapHistory.previousId(excluding: fromId),
              let channel = IPTVStore.shared.channel(id: previousId) else { return }
        let next = channel.asItem(now: IPTVStore.shared.nowAndNext(for: previousId).now)
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Sélection explicite depuis le browser in-player (le browser se ferme côté chrome).
    func selectChannel(_ id: String, categoryId: String) async {
        Preferences.set(categoryId, for: .liveGroup)
        IPTVStore.shared.invalidateZapWorkspace()
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        if fromId == id { return }
        guard let channel = IPTVStore.shared.channel(id: id) else { return }
        let pair = IPTVStore.shared.nowAndNext(for: id)
        let next = channel.asItem(now: pair.now)
        if let fromId { ZapHistory.note(fromId) }
        queueChannelChange(to: next)
    }

    func queueChannelChange(to next: Item) {
        pendingZapItem = next
        pendingZapRequest = nil
        zapAnchorId = next.id
        finding = next
        startupFailure = nil
        presentZapBanner(for: next)
        IPTVStore.shared.markZapStart()
        IPTVStore.shared.logZap("press")
        let pressed = zapTurn.press()
        if pressed.endPlayback {
            // Commit précédent avait déjà pris le créneau : le libérer avant le suivant.
            IPTVStore.shared.endPlayback()
        }
        zapTurn = pressed.next
        let token = zapTurn.token
        cancelZapWork()
        // Prefetch URL sans créneau pendant le debounce (barrière intacte sur le flux courant).
        zapPrefetchTask = Task {
            let resolved = await IPTVStore.shared.resolvePlayRequest(for: next)
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            if let resolved, resolved.item.id == next.id {
                pendingZapRequest = resolved
            }
        }
        zapDebounceTask = Task {
            let delayMs = UInt64(IPTVZapDebounce.delay * 1000)
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            // Laisse une chance au prefetch encore en cours (souvent déjà fini).
            if pendingZapRequest == nil, let prefetch = zapPrefetchTask {
                await prefetch.value
            }
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            let target = pendingZapItem
            let prefetched = pendingZapRequest
            pendingZapItem = nil
            pendingZapRequest = nil
            await commitChannelChange(to: target, prefetched: prefetched, token: token)
        }
    }

    func cancelZapWork() {
        zapDebounceTask?.cancel()
        zapDebounceTask = nil
        zapPrefetchTask?.cancel()
        zapPrefetchTask = nil
        zapEPGTask?.cancel()
        zapEPGTask = nil
    }

    /// Ferme le flux courant **avant** d’ouvrir le suivant (grâce barrière + un seul flux).
    func commitChannelChange(to next: Item?, prefetched: PlayRequest? = nil, token: UInt64) async {
        guard zapTurn.isCurrent(token) else { return }
        guard let next else {
            finding = nil
            dismissZapBanner(animated: false)
            return
        }
        finding = next
        defer {
            if zapTurn.isCurrent(token) { finding = nil }
        }
        startupFailure = nil
        // EPG ponctuel pour l’overlay (now/next) — sous-ensemble voisin, pas le guide mondial.
        zapEPGTask?.cancel()
        zapEPGTask = Task {
            await IPTVStore.shared.prefetchEPG(for: [next.id], limit: 2)
        }
        let reuse = prefetched?.item.id == next.id ? prefetched : nil
        // Zap doux : même PlayerModel / VideoSurface / bag ; HDMI non remis à nil.
        if let live = model, live.canSwitchLiveChannel {
            // Masque la surface noire pendant le trou stop → 1ʳᵉ frame.
            await live.captureZapFreezeFrame(generation: live.loadGeneration)
            guard zapTurn.isCurrent(token) else { return }
            live.prepareLiveChannelSwitch()
            guard zapTurn.isCurrent(token) else { return }
            guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
                dismissZapBanner(animated: false)
                if zapTurn.isCurrent(token) {
                    live.markChannelSwitchFailed(
                        IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                    )
                }
                return
            }
            guard noteZapSlot(token) else { return }
            live.switchLiveChannel(to: request)
            finishZapCommit(token)
            return
        }
        // Repli : première lecture / modèle hors service → stop + nouveau modèle.
        model?.stop()
        model = nil
        guard zapTurn.isCurrent(token) else { return }
        guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
            dismissZapBanner(animated: false)
            if zapTurn.isCurrent(token) {
                startupFailure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
            }
            return
        }
        guard noteZapSlot(token) else { return }
        await start(request)
        guard zapTurn.isCurrent(token), !Task.isCancelled else {
            model?.stop()
            IPTVStore.shared.endPlayback()
            return
        }
        finishZapCommit(token)
    }

    /// `beginPlayback` a réussi : une pression plus récente doit libérer ce créneau.
    func noteZapSlot(_ token: UInt64) -> Bool {
        guard zapTurn.isCurrent(token), !Task.isCancelled else {
            IPTVStore.shared.endPlayback()
            return false
        }
        if let marked = zapTurn.markSlotOpened(token: token) {
            zapTurn = marked
        }
        guard zapTurn.isCurrent(token) else {
            IPTVStore.shared.endPlayback()
            return false
        }
        return true
    }

    func finishZapCommit(_ token: UInt64) {
        guard let steady = zapTurn.finishCommit(token: token) else { return }
        zapTurn = steady
    }

    /// Visible tout de suite (pas d’animation d’entrée) : le contenu est là avant 100 ms.
    func presentZapBanner(for item: Item) {
        guard item.isChannel else { return }
        zapBannerPress &+= 1
        zapBannerChannelId = item.id
        zapBannerItemNumber = item.channelNumber
        ZapPhaseModel.shared.set(.idle)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            zapBannerShown = true
        }
    }

    func dismissZapBanner(animated: Bool) {
        guard zapBannerShown else { return }
        if animated {
            withAnimation(Motion.ease(Motion.base)) {
                zapBannerShown = false
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                zapBannerShown = false
            }
        }
    }
}
