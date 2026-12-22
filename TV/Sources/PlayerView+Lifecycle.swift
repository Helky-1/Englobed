import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit
// MARK: - Lifecycle / load

extension PlayerModel {
    func observe() {
        engine.$state
            .sink { [weak self] state in
                guard let self else { return }
                // Équivalent `.dropFirst()` : CurrentValue rejoue l’état du flux précédent.
                if self.ignoreInitialState {
                    self.ignoreInitialState = false
                    return
                }
                switch state {
                case .playing:
                    let firstPlayback = !self.started
                    self.started = true
                    if firstPlayback { self.onPlaybackStart?() }
                    self.setPaused(false)
                    self.reloadingQuality = false
                    self.startupWatch?.cancel()
                    self.startupWatch = nil
                    self.stallWatch?.cancel()
                    self.stallWatch = nil
                    if self.request.item.isChannel {
                        self.livePlaybackEstablished = true
                        self.liveStableBeganAt = Date()
                        ZapPhaseModel.shared.set(.idle)
                        IPTVStore.shared.notePlaybackSuccess(channelId: self.request.item.id)
                        IPTVStore.shared.logZap(
                            "playing",
                            fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                        )
                        if !self.didLogFirstFrame, self.engine.hasFirstFrameReadyForDisplay {
                            self.didLogFirstFrame = true
                            IPTVStore.shared.logZap(
                                "first-frame",
                                fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                            )
                            IPTVStore.shared.endZapTrace()
                        }
                        if self.engine.hasFirstFrameReadyForDisplay {
                            self.clearZapFreezeFrame()
                        }
                    }
                case .paused: self.setPaused(true)
                case .ended:
                    // Génération antérieure (stop / zap / repli) ou load pas encore commis.
                    guard self.committedGeneration > 0,
                          self.loadGeneration == self.committedGeneration else { return }
                    if self.reloadingQuality || self.switchingLiveChannel { return }
                    // Coupure mid-stream : reconnexion (créneau conservé) plutôt que fermer le lecteur.
                    if self.request.item.isChannel, self.isLive,
                       self.started || self.livePlaybackEstablished {
                        let generation = self.loadGeneration
                        self.recoveryTask?.cancel()
                        self.recoveryTask = Task { @MainActor in
                            await self.failOrRecoverLive(message: "stream ended", generation: generation)
                        }
                        return
                    }
                    // VOD / live non IPTV : `finished` → close → `stop()` → `endPlayback()`.
                    self.finished = true
                case .error(let message):
                    guard self.committedGeneration > 0,
                          self.loadGeneration == self.committedGeneration else { return }
                    if self.reloadingQuality { break }
                    AppLog.warn("player", "error: \(message)")
                    if self.request.item.isChannel {
                        let generation = self.loadGeneration
                        self.recoveryTask?.cancel()
                        self.recoveryTask = Task { @MainActor in
                            await self.failOrRecoverLive(message: message, generation: generation)
                        }
                    } else {
                        self.failure = AppLog.redact(message)
                    }
                default: break
                }
            }
            .store(in: &bag)
        Publishers.CombineLatest3(engine.$isBuffering, engine.$isSeeking, engine.$hasFirstFrameReadyForDisplay)
            .sink { [weak self] buffering, seeking, ready in
                guard let self else { return }
                let nextWaiting = buffering || seeking || !ready
                let becameWaiting = nextWaiting && !self.waiting
                let leftWaiting = !nextWaiting && self.waiting
                self.waiting = nextWaiting
                if becameWaiting, self.started, self.request.item.isChannel, self.failure == nil {
                    if case .reconnecting = ZapPhaseModel.shared.phase {
                        // Pastille reconnexion prioritaire sur « tampon ».
                    } else {
                        ZapPhaseModel.shared.set(.buffering)
                    }
                    self.armStallWatchdog()
                } else if leftWaiting {
                    self.stallWatch?.cancel()
                    self.stallWatch = nil
                    if self.started, self.request.item.isChannel,
                       ZapPhaseModel.shared.phase == .buffering {
                        ZapPhaseModel.shared.set(.idle)
                    }
                }
                if ready, self.started, self.isLive, self.request.item.isChannel,
                   !self.didLogFirstFrame, self.loadGeneration > 0 {
                    self.didLogFirstFrame = true
                    IPTVStore.shared.logZap(
                        "first-frame",
                        fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                    )
                    IPTVStore.shared.endZapTrace()
                }
                if ready, self.loadGeneration > 0 {
                    self.clearZapFreezeFrame()
                }
            }
            .store(in: &bag)
        engine.clock.$currentTime
            .throttle(for: .milliseconds(250), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] time in
                guard let self else { return }
                self.rawPosition = time
                self.clock.setPosition(time)
                self.refreshSkipCursor()
                self.maybePrefetchNextIntro()
            }
            .store(in: &bag)
        engine.$duration.sink { [weak self] value in
            guard let self else { return }
            self.clock.setDuration(value)
            // The last chapter runs to the end, which a later duration moves.
            self.combineSegments()
            self.refreshSkipCursor()
            self.seekTwitchVodDelayIfNeeded(duration: value)
        }.store(in: &bag)
        engine.$mediaChapters.sink { [weak self] in
            self?.fileChapters = $0
            self?.mergeChapters()
        }.store(in: &bag)
        engine.clock.$bufferedPosition
            .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] value in
                self?.clock.setBuffered(value)
            }
            .store(in: &bag)
        engine.$audioTracks.sink { [weak self] in self?.audioTracks = $0 }.store(in: &bag)
        engine.$subtitleTracks.sink { [weak self] in self?.subtitleTracks = $0 }.store(in: &bag)
        engine.$activeAudioTrackIndex.sink { [weak self] in self?.activeAudio = $0 }.store(in: &bag)
        engine.$activeSubtitleTrackIndex.sink { [weak self] in self?.activeSubtitle = $0 }.store(in: &bag)
        engine.$subtitleCues.sink { [weak self] in self?.overlay.setCues($0) }.store(in: &bag)
        engine.clock.$sourceTime.sink { [weak self] in self?.overlay.setTime($0) }.store(in: &bag)
        Publishers.CombineLatest(engine.$sourceVideoWidth, engine.$sourceVideoHeight)
            .sink { [weak self] width, height in
                guard let self else { return }
                let aspect = self.engine.sourceVideoPixelAspectRatio
                self.overlay.videoSize = CGSize(width: Double(width) * (aspect > 0 ? aspect : 1), height: Double(height))
            }
            .store(in: &bag)
    }

    func start() {
        guard loadTask == nil else { return }
        let resolved = request.source.path.flatMap(URL.init(string:))
        guard let url = resolved, isPlayablePlaybackURL(url) else {
            failure = L("This version has no address to play.")
            return
        }
        let options = makeLoadOptions()
        if isLive { liveLoadOptions = options }

        // The engine is shared: a title starts at the usual delay, whatever the last one was set to.
        audioDelay = defaultAudioDelay
        overview = request.item.overview
        // IntroDB en parallèle du load — ne retarde jamais le démarrage du flux.
        extrasTask?.cancel()
        if startupPlan.loadExtras {
            extrasTask = Task { [weak self] in await self?.loadExtras() }
        }
        beginLoad(url: url, options: options, reportStart: true)
    }

    func makeLoadOptions() -> LoadOptions {
        var options = LoadOptions()
        var headers = request.source.requiredHttpHeaders ?? [:]
        // User-Agent optionnel IPTV uniquement (vide = comportement moteur actuel).
        if request.item.isChannel {
            let agent = iptvUserAgent.trimmingCharacters(in: .whitespacesAndNewlines)
            if !agent.isEmpty { headers["User-Agent"] = agent }
        }
        options.httpHeaders = headers
        // The engine writes the display criteria itself, following the Apple TV's Match Content setting.
        options.matchContentEnabled = Self.window?.avDisplayManager.isDisplayCriteriaMatchingEnabled ?? true
        // Serves Dolby Vision profile 8 as profile 5 on a TV without Dolby Vision; ignored on one with it.
        options.forceDolbyVisionOnNonDVDisplay = true
        options.externalSubtitles = serverSubtitles()
        // Prefer French audio when present; no default subtitle (annexe A.6 / spec EnglobeD).
        let streams = request.source.mediaStreams ?? []
        var audioLangs = tracks.audioLanguages
        if !audioLangs.contains(where: { $0.lowercased().hasPrefix("fr") }) {
            audioLangs = ["fra", "fr", "fre"] + audioLangs
        }
        options.preferredAudioLanguages = audioLangs
        let audio = tracks.audioStream(in: streams)
        audioStreamIndex = audio?.index.map(Int32.init)
        // Aucun sous-titre par défaut.
        options.preferredSubtitleLanguages = []
        options.initialSubtitleTrackID = nil
        _ = streams
        // Sound shaped as the Apple TV's settings ask, and its usual delay.
        options.audioShaping = audioShaping
        options.audioDelaySeconds = defaultAudioDelay
        // TrueHD Atmos and DTS:X with their heights, rendered for the receiver's speakers and sent to it
        // as Dolby MAT (tvOS 26 and later); off, they play as their 7.1 channels.
        options.objectAudioRendering = speakers.map { .render($0) } ?? .off
        options.isLive = isLive
        options.audioOnly = request.isMusicPlayback
        if isLive {
            // Live-only : fenêtre glissante + éviction moteur (pas de DVR / soft-reload app).
            options.dvrWindowSeconds = nil
            // Host sticky : l’app pose HDMI une fois, puis ne renégocie plus au zap (pas de logo HDR).
            options.displayCriteriaOwner = .host
        }
        // Stabilité du direct : chaînes IPTV seulement. Lu à chaque load / zap (pas en cours de lecture).
        if request.item.isChannel, !request.item.isTwitchStream {
            let values = LiveStabilityProfile.engineValues(for: Self.storedLiveStability())
            if let join = values.joinProfile {
                options.liveJoinProfile = join == .fastZap ? .fastZap : .standard
            }
            if let cushion = values.edgeCushionSeconds {
                options.liveEdgeCushionSeconds = cushion
            }
        }
        // Twitch Enhanced Broadcasting (Gotaga, etc.) sert du HLS fMP4 (`#EXT-X-MAP` + `.mp4`).
        // L’ingest live d’AetherEngine ne gère que du MPEG-TS → `unsupportedSegmentFormat`.
        // AVPlayer via `nativeRemoteHLS` lit les deux formes (TS classique et fMP4).
        if request.item.isTwitchStream {
            options.nativeRemoteHLS = true
        }
        if request.isYouTubePlayback, isLive {
            options.nativeRemoteHLS = true
        }
        return options
    }

    func reloadLive(url: URL) {
        reloadingQuality = true
        failure = nil
        finished = false
        waiting = true
        loadTask?.cancel()
        stopProgressTicks()
        // Ne pas appeler stop() ici : le `.ended` fermerait le PlayerScreen.
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        beginLoad(url: url, options: options, reportStart: false)
    }

    func beginLoad(url: URL, options: LoadOptions, reportStart: Bool) {
        resetYouTubeLiveCaptions()
        loadGeneration &+= 1
        didLogFirstFrame = false
        let generation = loadGeneration
        if isLive { activeLiveURL = url }
        AppLog.info("player", "load \(request.item.id) source=\(request.source.ownId) host=\(url.host ?? "?")")
        if request.item.isChannel {
            IPTVStore.shared.logZap("load", fields: "host=\(url.host ?? "?")")
        }
        // Nouveau load : arrêter l’ancien moniteur (reprise après play()).
        stopTwitchAdMonitor(restoreVolume: true)
        stopProgressTicks()
        armStartupTimeout()
        loadTask = Task { [weak self] in
            guard let self else { return }
            var loadOptions = options
            do {
                // Anime upscaling, decided before the load so the first frame is already upscaled.
                if self.startupPlan.checkAnime, await self.isAnime() {
                    loadOptions.upscalesLowResolutionVideo = true
                    loadOptions.upscaleScaler = .lineArt
                    AppLog.info("player", "anime upscaling on")
                }
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                if self.request.item.isChannel {
                    IPTVStore.shared.logZap(
                        "engine-load",
                        fields: "host=\(url.host ?? "?") pipeline-pending=1"
                    )
                }
                let start = self.isLive ? nil : self.request.startMs.map { $0 / 1000 }
                try await self.engine.load(url: url, startPosition: start, options: loadOptions,
                                           audioSourceStreamIndex: self.audioStreamIndex)
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                self.registerYouTubeLiveCaptions()
                self.committedGeneration = generation
                // Première écriture seulement (sticky) si Match frame rate et/ou dynamic range.
                if self.isLive, self.liveDisplay.rate || self.liveDisplay.range {
                    self.matchLiveDisplay()
                }
                if loadOptions.autoplay {
                    self.engine.play()
                } else {
                    self.engine.pause()
                }
                self.preferFrenchAudioIfAvailable()
                self.emitProgress(immediate: false)
                self.armProgressTicks()
                self.configureTwitchAdProtectionAfterLoad()
            } catch is CancellationError {
            } catch {
                AppLog.warn("player", "load failed: \(error)")
                self.reloadingQuality = false
                self.startupWatch?.cancel()
                self.startupWatch = nil
                // Ne jamais afficher une URL Xtream complète (user/pass dans le chemin).
                if self.request.item.isChannel {
                    await self.failOrRecoverLive(
                        message: error.localizedDescription,
                        generation: generation
                    )
                } else {
                    self.failure = AppLog.redact(error.localizedDescription)
                }
            }
        }
    }

    func armStartupTimeout() {
        loadBeganAt = Date().timeIntervalSince1970
        started = false
        startupWatch?.cancel()
        let generation = loadGeneration
        let probe = isLive && request.item.isChannel && IPTVStore.shared.shouldProbeTS(channelId: request.item.id)
        startupWatch = Task { [weak self] in
            if probe {
                try? await Task.sleep(for: .seconds(PlaybackStartup.formatProbeSeconds))
                guard let self, !Task.isCancelled, generation == self.loadGeneration else { return }
                let began = self.loadBeganAt ?? Date().timeIntervalSince1970
                if PlaybackStartup.didTimeOut(
                    loadBeganAt: began,
                    now: Date().timeIntervalSince1970,
                    hasStarted: self.started,
                    hasFailure: self.failure != nil,
                    timeout: PlaybackStartup.formatProbeSeconds
                ) {
                    if let url = await IPTVStore.shared.hlsFallbackURL(
                        channelId: self.request.item.id,
                        failureMessage: nil
                    ) {
                        guard !Task.isCancelled, generation == self.loadGeneration,
                              !self.started, self.failure == nil else {
                            IPTVStore.shared.releaseLiveFormatClaim()
                            return
                        }
                        IPTVStore.shared.commitLiveFormatHLS()
                        self.switchLiveURL(url)
                        return
                    }
                }
            }
            let full = PlaybackStartup.timeoutSeconds
            let rest = max(0, full - (probe ? PlaybackStartup.formatProbeSeconds : 0))
            if rest > 0 {
                try? await Task.sleep(for: .seconds(rest))
            }
            guard let self, !Task.isCancelled, generation == self.loadGeneration else { return }
            let began = self.loadBeganAt ?? Date().timeIntervalSince1970
            if PlaybackStartup.didTimeOut(
                loadBeganAt: began,
                now: Date().timeIntervalSince1970,
                hasStarted: self.started,
                hasFailure: self.failure != nil,
                timeout: full
            ) {
                self.failStartupTimeout()
            }
        }
    }

    /// Timeout 20 s : stop moteur + libération du créneau. Back rappellera `endPlayback()`, no-op.
    func failStartupTimeout() {
        AppLog.warn("player", "startup timeout \(Int(PlaybackStartup.timeoutSeconds))s")
        // Invalide la génération avant `stop`, pour qu’un `.ended` ne ferme pas l’écran.
        loadGeneration &+= 1
        loadTask?.cancel()
        stallWatch?.cancel()
        stallWatch = nil
        recoveryTask?.cancel()
        stopProgressTicks()
        resetYouTubeLiveCaptions()
        engine.stop()
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        if request.item.isChannel {
            // « startup timeout » n’est pas un ban : `classify` → nil, le breaker lecture reste fermé.
            IPTVStore.shared.handleStreamOpenFailure(
                channelId: request.item.id,
                message: "startup timeout"
            )
        }
        failure = L("Playback didn't start in time. Check the stream and try again.")
        waiting = false
    }

    /// Remplace l’URL live sans second créneau. Le `.ended` du `stop` vise la génération abandonnée.
    func switchLiveURL(_ url: URL) {
        loadGeneration &+= 1
        loadTask?.cancel()
        engine.stop()
        failure = nil
        finished = false
        waiting = true
        started = false
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        beginLoad(url: url, options: options, reportStart: false)
    }


    func stop() {
        guard !stopped else { return }
        stopped = true
        switchingLiveChannel = false
        // Avant `endPlayback` : sleep reconnexion / max-connections ne doit pas rouvrir après Back.
        recoveryTask?.cancel()
        loadTask?.cancel()
        startupWatch?.cancel()
        stallWatch?.cancel()
        stallWatch = nil
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        // Une seule libération de créneau (y compris si une reconnexion était en cours).
        if isLive, !request.isYouTubePlayback { IPTVStore.shared.endPlayback() }
        if wroteCriteria {
            Self.window?.avDisplayManager.preferredDisplayCriteria = nil
            wroteCriteria = false
            lastHostDisplayCriteria = nil
        }
        clearZapFreezeFrame()
        stopProgressTicks()
        // Flush bibliothèque AVANT de couper `onProgress` (sinon no-op → épisode non « vu »).
        // Ne pas annuler `progressSyncTask` : le push cloud du flush doit pouvoir finir.
        emitProgress(immediate: true)
        onProgress = nil
        extrasTask?.cancel()
        resetYouTubeLiveCaptions()
        stopTwitchAdMonitor(restoreVolume: true)
        if !request.isYouTubePlayback {
            IntroDB.cancelInFlight()
        }
        bag.removeAll()
        overlay.clear()
        if request.isMusicPlayback {
            MusicNowPlaying.reset(engine: engine)
        }
        engine.stop(resetDisplayCriteria: true, finalTeardown: true)
    }

    func retryPlayback() async {
        guard !stopped else { return }
        if request.isYouTubePlayback {
            await retryYouTubePlayback()
            return
        }
        guard !isLive else { return }
        guard let url = request.source.path.flatMap(URL.init(string:)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            failure = L("This version has no address to play.")
            return
        }
        failure = nil
        finished = false
        waiting = true
        loadTask?.cancel()
        beginLoad(url: url, options: makeLoadOptions(), reportStart: true)
    }

    /// Resolved YouTube URLs expire. Invalidate the failed load while resolving,
    /// then commit only the newest URL so an older retry cannot win the race.
    /// Keep the request identity, item, trailer flag, position, queue and audio choices intact.
    private func retryYouTubePlayback() async {
        guard let videoID = request.resolvedYouTubeVideoID else {
            failure = L("This YouTube video didn't play.")
            waiting = false
            return
        }
        let generation = loadGeneration &+ 1
        loadGeneration = generation
        loadTask?.cancel()
        failure = nil
        finished = false
        waiting = true

        do {
            let stream = try await YouTube.resolve(videoID: videoID, itag: request.youtubeItag)
            guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
            guard let scheme = stream.url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                failure = L("This version has no address to play.")
                waiting = false
                return
            }
            var source = request.source
            source.path = stream.url.absoluteString
            source.requiredHttpHeaders = stream.httpHeaders.isEmpty ? nil : stream.httpHeaders
            source.isInfiniteStream = stream.isLive ? true : nil
            request.source = source
            request.youtubeCaptionTracks = stream.captionTracks
            if !stream.progressiveFormats.isEmpty {
                request.youtubeProgressiveFormats = stream.progressiveFormats
            }
            if request.rememberYouTubeRecent {
                request.startMs = YouTubeProgressStore.resumeMs(for: videoID)
            }
            var options = makeLoadOptions()
            options.autoplay = !paused
            beginLoad(url: stream.url, options: options, reportStart: true)
        } catch {
            guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
            AppLog.warn("youtube", "playback retry failed: \(error.localizedDescription)")
            failure = L("This YouTube video didn't play.")
            waiting = false
        }
    }

    /// Relance le même flux live après une erreur (sans recreer le modèle).
    /// Le timeout a déjà libéré le créneau : `reopenPlayback` en reprend un, sans second `close`.
    func retryLiveLoad() {
        guard isLive, !stopped else { return }
        let url = activeLiveURL ?? request.source.path.flatMap(URL.init(string:))
        guard let url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            failure = L("This channel didn't play.")
            return
        }
        failure = nil
        finished = false
        waiting = true
        started = false
        recoveryGeneration = nil
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        stallWatch?.cancel()
        stallWatch = nil
        // Abandonne la génération courante avant `stop` : le `.ended` ne ferme pas l’écran.
        loadGeneration &+= 1
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        recoveryTask?.cancel()
        engine.stop()
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        loadTask = Task { [weak self] in
            guard let self else { return }
            let ok = await IPTVStore.shared.reopenPlayback(channelId: self.request.item.id)
            guard !Task.isCancelled else { return }
            guard ok else {
                self.failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                return
            }
            // `beginLoad` remplace `loadTask` par la tâche de chargement moteur.
            self.beginLoad(url: url, options: options, reportStart: false)
        }
    }
}
