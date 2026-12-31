import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit
// MARK: - Lifecycle

extension PlayerScreen {
    func start(_ originalRequest: PlayRequest) async {
        if let owner = originalRequest.iptvPlaybackOwner,
           !IPTVStore.shared.isCurrentOwner(owner) {
            return
        }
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
        if let owner = request.iptvPlaybackOwner,
           !IPTVStore.shared.isCurrentOwner(owner) {
            return
        }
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
            sponsorBlockModes: prefs.youtubeSponsorBlockModes,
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
            // Ids d’épisodes pour écrire `state.watched` (coches fiche série), ids de
            // lookup bibliothèque (crosswalk tt/tmdb/ancres, ST-011) et `_id` préféré.
            let context = await StremioLibraryBridge.episodeLibraryContext(for: item, session: session)
            let episodeIDs = context?.episodeIDs
            let lookupIDs = context?.lookupIDs ?? []
            let preferredLibraryID = context?.preferredLibraryID
            player.onProgress = { [weak player] position, duration, immediate in
                let seriesKey = item.isEpisode
                    ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
                    : item.stremioID
                // Crosswalk (ST-011) : réutilise la ligne existante quel que soit son alias,
                // sinon le bridge crée un doublon sous `seriesKey` (progression/watched divisés).
                let known = library.item(
                    matching: lookupIDs + [seriesKey, item.stremioID],
                    nameHint: item.seriesName ?? item.name
                )
                let row = StremioLibraryBridge.item(
                    from: item,
                    positionSeconds: position,
                    durationSeconds: duration,
                    existing: known,
                    episodeIDs: episodeIDs,
                    preferredLibraryID: preferredLibraryID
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
        if let owner = request.iptvPlaybackOwner,
           !IPTVStore.shared.isCurrentOwner(owner) {
            return
        }
        iptvPlaybackOwner = request.iptvPlaybackOwner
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
        let outcome = await session.services.subtitles.subtitles(
            type: type, id: id, addons: session.services.installed
        )
        // Une erreur de sous-titres ne doit jamais empêcher la lecture : on ajoute ceux qui ont
        // répondu et on journalise les échecs (hors annulation) sans les afficher à l'utilisateur.
        for failure in outcome.displayableFailures {
            AppLog.warn("subtitles", "\(failure.addonName) (\(failure.addonID)): \(failure.kind.rawValue) — \(failure.detail ?? "")")
        }
        player.addStremioSubtitles(outcome.subtitles)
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
            IPTVStore.shared.endPlayback(
                owner: iptvPlaybackOwner ?? request.iptvPlaybackOwner
            )
        }
        close()
    }
}
