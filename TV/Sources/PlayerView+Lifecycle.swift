import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit

// MARK: - Lifecycle

extension PlayerModel {
    func observe() {
        engine.$state
            .sink { [weak self] state in
                guard let self else { return }
                self.updateYouTubeAudioSelectionAvailability()
                // Équivalent `.dropFirst()` : CurrentValue rejoue l’état du flux précédent.
                if self.ignoreInitialState {
                    self.ignoreInitialState = false
                    return
                }
                switch state {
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
                    self.onFinished?()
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
        Publishers.CombineLatest(engine.$playbackPhase, engine.$hasFirstFrameReadyForDisplay)
            .sink { [weak self] phase, ready in
                guard let self else { return }
                if self.ignoreInitialPlaybackPhase {
                    self.ignoreInitialPlaybackPhase = false
                    return
                }
                self.handle(playbackPhase: phase, hasFirstFrame: ready)
            }
            .store(in: &bag)
        engine.liveResumeClamped
            .sink { [weak self] clamp in
                guard let self, self.request.item.isChannel, self.isLive else { return }
                AppLog.info(
                    "player",
                    "live resume clamped cause=\(clamp.cause) skipped=\(clamp.skippedSeconds) behind=\(clamp.behindLiveSeconds)"
                )
                switch clamp.cause {
                case .pause:
                    break
                case .stall, .outage:
                    self.stallWatch?.cancel()
                    self.stallWatch = nil
                    self.recoveryTask?.cancel()
                    self.recoveryTask = nil
                    self.recoveryGeneration = nil
                    self.liveStableBeganAt = Date.now
                }
            }
            .store(in: &bag)
        engine.clock.$currentTime
            .throttle(for: .milliseconds(250), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] time in
                guard let self else { return }
                self.rawPosition = time
                self.clock.setPosition(time)
                if self.acceptsPublishedLiveState {
                    self.liveState.setPosition(time)
                }
                self.refreshSkipCursor()
                self.maybePrefetchNextIntro()
            }
            .store(in: &bag)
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
        engine.$audioTracks.sink { [weak self] in
            guard let self, self.acceptsPublishedTrackState else { return }
            self.audioTracks = $0
            self.restoreYouTubeAudioTrack()
        }.store(in: &bag)
        engine.$subtitleTracks.sink { [weak self] in
            guard let self, self.acceptsPublishedTrackState else { return }
            self.subtitleTracks = $0
            self.restoreYouTubeSubtitlePreference()
        }.store(in: &bag)
        engine.$videoRoute.sink { [weak self] _ in
            self?.updateYouTubeAudioSelectionAvailability()
        }.store(in: &bag)
        engine.$isSourceSeekable.sink { [weak self] _ in
            self?.updateYouTubeAudioSelectionAvailability()
        }.store(in: &bag)
        engine.clock.$seekableLiveRange.sink { [weak self] in
            guard let self, self.acceptsPublishedLiveState else { return }
            self.liveState.setRange($0)
        }.store(in: &bag)
        engine.clock.$behindLiveSeconds.sink { [weak self] in
            guard let self, self.acceptsPublishedLiveState else { return }
            self.liveState.setBehindLiveSeconds($0)
        }.store(in: &bag)
        engine.clock.$isAtLiveEdge.sink { [weak self] in
            guard let self, self.acceptsPublishedLiveState else { return }
            self.liveState.setAtLiveEdge($0)
        }.store(in: &bag)
        engine.$activeAudioTrackIndex.sink { [weak self] in
            guard let self, self.acceptsPublishedTrackState else { return }
            self.activeAudio = $0
        }.store(in: &bag)
        engine.$activeSubtitleTrackIndex.sink { [weak self] in
            guard let self, self.acceptsPublishedTrackState else { return }
            self.activeSubtitle = $0
        }.store(in: &bag)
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

    func observeDuration(generation: UInt64) {
        durationCancellable?.cancel()
        ignoreInitialDuration = true
        durationCancellable = engine.$duration.sink { [weak self] value in
            guard let self, generation == self.loadGeneration else { return }
            if self.ignoreInitialDuration {
                self.ignoreInitialDuration = false
                return
            }
            self.updateYouTubeAudioSelectionAvailability()
            self.clock.setDuration(value)
            // The last chapter runs to the end, which a later duration moves.
            self.combineSegments()
            self.refreshSkipCursor()
            self.seekTwitchVodDelayIfNeeded(duration: value, generation: generation)
        }
    }

    func start() {
        guard loadTask == nil else { return }
        nativeHLSFallbackActive = false
        let resolved = request.source.path.flatMap(URL.init(string:))
        guard let url = resolved, isPlayablePlaybackURL(url) || isPlayableYouTubeManifest(url) else {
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
        sponsorBlockTask?.cancel()
        if startupPlan.loadExtras {
            extrasTask = Task { [weak self] in await self?.loadExtras() }
        }
        beginLoad(url: url, options: options, reportStart: true)
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        _ = advanceLoadGeneration()
        liftTask?.cancel()
        liftTask = nil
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
        sponsorBlockTask?.cancel()
        resetYouTubeLiveCaptions()
        stopTwitchAdMonitor(restoreVolume: true)
        if !request.isYouTubePlayback {
            IntroDB.cancelInFlight()
        }
        durationCancellable?.cancel()
        durationCancellable = nil
        bag.removeAll()
        overlay.clear()
        if request.isMusicPlayback {
            MusicNowPlaying.reset(engine: engine)
        }
        engine.stop(resetDisplayCriteria: true, finalTeardown: true)
    }

}
