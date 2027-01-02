import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit

// MARK: - Load

extension PlayerModel {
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
        options.deinterlaceDecomb = deinterlaceDecomb
        options.isLive = isLive
        options.audioOnly = request.isMusicPlayback
        if isLive {
            options.dvrWindowSeconds = isYouTubeAdvancedPlayback
                ? youTubePreferences.dvrWindowSeconds
                : nil
            options.liveRebufferResumeSeconds = LivePlaybackPolicy.rebufferResumeSeconds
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
        // L’ingest fMP4 est opt-in pendant sa validation ; le bypass natif reste le fallback.
        if request.item.isTwitchStream {
            options.nativeRemoteHLS = LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
                isLive: isLive,
                fallbackAlreadyActive: nativeHLSFallbackActive,
                ingestOptIn: Self.storedLocalFlag("twitch.engineLiveIngest")
            )
        }
        if request.isYouTubePlayback, isLive {
            options.nativeRemoteHLS = LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
                isLive: isLive,
                fallbackAlreadyActive: nativeHLSFallbackActive,
                ingestOptIn: Self.storedLocalFlag("youtube.engineLiveIngest")
            )
        }
        applyVODOptions(to: &options)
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

    func cleanupEngine(afterStaleLoad gate: PlayerPlaybackEventGate, cancelled: Bool) {
        let context = playbackEventContext(for: gate)
        let hasActiveReplacementLease = request.item.isChannel && IPTVStore.shared.lease.owner != nil
        guard allowsPlaybackStaleLoadEngineCleanup(
            gate: gate,
            context: context,
            cancelled: cancelled,
            hasActiveReplacementLease: hasActiveReplacementLease
        ) else {
            return
        }
        _ = advanceLoadGeneration()
        playbackBag.removeAll()
        durationCancellable?.cancel()
        durationCancellable = nil
        startupWatch?.cancel()
        startupWatch = nil
        recoveryTask?.cancel()
        recoveryTask = nil
        engine.stop(resetDisplayCriteria: false)
    }

    func beginLoad(url: URL, options: LoadOptions, reportStart: Bool) {
        resetYouTubeLiveCaptions()
        liveState.reset()
        youTubeAudioSelectionAvailable = false
        lastYouTubeAudioRestoreKey = nil
        lastYouTubeSubtitleRestoreKey = nil
        if isYouTubeAdvancedPlayback {
            audioTracks = []
            subtitleTracks = []
            activeAudio = nil
            activeSubtitle = nil
            youTubeAudioTrackFallbackMessage = nil
            youTubeSubtitleTrackFallbackMessage = nil
        }
        let generation = advanceLoadGeneration()
        // Toute recovery antérieure appartient à une génération obsolète : libérer la référence
        // pour que `armStallWatchdog` (garde `recoveryTask == nil`) puisse se réarmer.
        // Pas de `.cancel()` ici : `beginLoad` peut être appelé depuis la recovery task elle-même
        // (via `switchLiveURL`) — la tâche courante achève son exécution naturellement, ses gardes
        // de génération la font sortir si elle était obsolète.
        recoveryTask = nil
        let loadGate = makePlaybackEventGate(generation: generation, requiresCommit: false)
        observePlayback(generation: generation)
        observeDuration(generation: generation)
        didLogFirstFrame = false
        if isLive { activeLiveURL = url }
        let logItemID = request.isYouTubePlayback ? "youtube" : request.item.id
        let logSourceID = request.isYouTubePlayback ? "youtube" : request.source.ownId
        AppLog.info("player", "load \(logItemID) source=\(logSourceID) host=\(url.host ?? "?")")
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
            let engineLoadStartedAt = Date()
            guard loadGate.accepts(
                self.playbackEventContext(for: loadGate),
                cancelled: Task.isCancelled
            ) else {
                return
            }
            if self.request.isYouTubePlayback {
                YouTubeDiagnosticsStore.shared.record(
                    stage: "engine.load.start",
                    resolutionID: self.request.youtubeResolutionID,
                    videoID: self.request.resolvedYouTubeVideoID?.rawValue,
                    clientName: self.request.youtubeClientName,
                    message: "loadRequested"
                )
            }
            do {
                // Anime upscaling, decided before the load so the first frame is already upscaled.
                if self.animeUpscalingRequested {
                    loadOptions.upscalesLowResolutionVideo = true
                    loadOptions.upscalesFullHDVideo = true
                    loadOptions.upscaleScaler = .lineArt
                    AppLog.info("player", "anime upscaling on")
                }
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    return
                }
                if self.request.item.isChannel {
                    IPTVStore.shared.logZap(
                        "engine-load",
                        fields: "host=\(url.host ?? "?") pipeline-pending=1"
                    )
                }
                let start = self.isLive ? nil : self.request.startMs.map { $0 / 1000 }
                try await self.engine.load(url: url, startPosition: start, options: loadOptions,
                                           audioSourceStreamIndex: self.audioStreamIndex)
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    self.cleanupEngine(afterStaleLoad: loadGate, cancelled: Task.isCancelled)
                    return
                }
                if self.request.isYouTubePlayback {
                    YouTubeDiagnosticsStore.shared.record(
                        stage: "engine.loaded",
                        resolutionID: self.request.youtubeResolutionID,
                        videoID: self.request.resolvedYouTubeVideoID?.rawValue,
                        clientName: self.request.youtubeClientName,
                        duration: Date().timeIntervalSince(engineLoadStartedAt),
                        message: "loadSucceeded"
                    )
                }
                self.committedGeneration = generation
                self.adoptPublishedYouTubeTracks()
                self.updateYouTubeAudioSelectionAvailability()
                self.restorePublishedLiveState()
                self.registerYouTubeLiveCaptions()
                self.adoptPublishedYouTubeTracks()
                self.restoreYouTubePlaybackPreferences()
                // Première écriture seulement (sticky) si Match frame rate et/ou dynamic range.
                if self.isLive, self.liveDisplay.rate || self.liveDisplay.range {
                    self.matchLiveDisplay()
                }
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    self.cleanupEngine(afterStaleLoad: loadGate, cancelled: Task.isCancelled)
                    return
                }
                if loadOptions.autoplay {
                    self.engine.play()
                } else {
                    self.engine.pause()
                }
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    return
                }
                if self.isYouTubeAdvancedPlayback {
                    self.restoreYouTubeAudioTrack()
                } else {
                    self.preferFrenchAudioIfAvailable()
                }
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    return
                }
                self.emitProgress(immediate: false)
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    return
                }
                self.armProgressTicks()
                self.configureTwitchAdProtectionAfterLoad()
            } catch is CancellationError {
            } catch {
                guard loadGate.accepts(
                    self.playbackEventContext(for: loadGate),
                    cancelled: Task.isCancelled
                ) else {
                    return
                }
                if self.request.isYouTubePlayback {
                    YouTubeDiagnosticsStore.shared.record(
                        stage: "engine.load.failure",
                        resolutionID: self.request.youtubeResolutionID,
                        videoID: self.request.resolvedYouTubeVideoID?.rawValue,
                        clientName: self.request.youtubeClientName,
                        duration: Date().timeIntervalSince(engineLoadStartedAt),
                        message: YouTubeDiagnosticsStore.redacted(String(describing: error))
                    )
                }
                if self.fallbackToNativeHLS(
                    url: url, options: loadOptions, reportStart: reportStart,
                    generation: generation, error: error
                ) {
                    return
                }
                if self.request.isYouTubePlayback,
                   self.scheduleYouTubeClientFailover(message: String(describing: error)) {
                    return
                }
                let failureMessage = self.request.isYouTubePlayback
                    ? YouTubeDiagnosticsStore.redacted(String(describing: error))
                    : AppLog.redact(error.localizedDescription)
                AppLog.warn("player", "load failed: \(failureMessage)")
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
                    self.failure = failureMessage
                }
            }
        }
    }

    /// Remplace l’URL live sans second créneau. Le `.ended` du `stop` vise la génération abandonnée.
    func switchLiveURL(_ url: URL) {
        _ = advanceLoadGeneration()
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


}
