import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit

// MARK: - Recovery / retry

extension PlayerModel {
    func armStartupTimeout() {
        loadBeganAt = Date().timeIntervalSince1970
        started = false
        startupWatch?.cancel()
        let generation = loadGeneration
        let channelID = request.item.id
        let owner = request.iptvPlaybackOwner
        if request.item.isChannel, !IPTVStore.shared.isCurrentOwner(owner) { return }
        let probe = isLive && request.item.isChannel && IPTVStore.shared.shouldProbeTS(
            channelId: channelID,
            owner: owner
        )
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
                        channelId: channelID,
                        owner: owner,
                        failureMessage: nil
                    ) {
                        guard !Task.isCancelled, generation == self.loadGeneration,
                              self.request.iptvPlaybackOwner == owner,
                              IPTVStore.shared.isCurrentOwner(owner),
                              !self.started, self.failure == nil else {
                            IPTVStore.shared.releaseLiveFormatClaim(owner: owner)
                            return
                        }
                        guard IPTVStore.shared.commitLiveFormatHLS(owner: owner) else { return }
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
            if self.request.item.isChannel {
                guard self.request.iptvPlaybackOwner == owner,
                      IPTVStore.shared.isCurrentOwner(owner) else { return }
            }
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

    /// Timeout 20 s : stop moteur + libération du créneau. Back rappellera `endPlayback(owner:)`, no-op.
    func failStartupTimeout() {
        AppLog.warn("player", "startup timeout \(Int(PlaybackStartup.timeoutSeconds))s")
        if request.isYouTubePlayback,
           scheduleYouTubeClientFailover(message: "startup timeout") {
            stallWatch?.cancel()
            stallWatch = nil
            stopProgressTicks()
            resetYouTubeLiveCaptions()
            engine.stop()
            livePlaybackEstablished = false
            liveReconnectAttempt = 0
            liveStableBeganAt = nil
            return
        }
        // Invalide la génération avant `stop`, pour qu’un `.ended` ne ferme pas l’écran.
        _ = advanceLoadGeneration()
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
                owner: request.iptvPlaybackOwner,
                message: "startup timeout"
            )
        }
        failure = L("Playback didn't start in time. Check the stream and try again.")
        waiting = false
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
    func retryYouTubePlayback(isAutomatic: Bool = false) async {
        guard let videoID = request.resolvedYouTubeVideoID else {
            failure = L("This YouTube video didn't play.")
            waiting = false
            return
        }
        let generation = advanceLoadGeneration()
        loadTask?.cancel()
        failure = nil
        finished = false
        waiting = true

        let clientCount: Int
        if isAutomatic {
            clientCount = 0
        } else {
            let configuration = await YouTube.configurationSnapshot()
            clientCount = configuration.configuration.clients.count
        }
        let excluded = YouTubePlaybackPolicy.failoverExclusions(
            failedClientNames: youtubeEngineFailedClientNames,
            currentClientName: request.youtubeClientName,
            clientCount: clientCount,
            isAutomatic: isAutomatic
        )
        youtubeEngineFailedClientNames = excluded
        guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }

        do {
            let stream = try await YouTube.resolve(
                videoID: videoID,
                maximumHeight: request.youtubeMaximumHeight,
                excludedClientNames: excluded
            )
            guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
            guard stream.hasPlayableURL else {
                failure = L("This version has no address to play.")
                waiting = false
                return
            }
            request.apply(youtube: stream)
            if request.usesYouTubeLocalActivity {
                await YouTubeLocalDataCenter.shared.load()
                guard YouTubeLocalDataCenter.shared.isLoaded else {
                    failure = L("The player couldn't start.")
                    waiting = false
                    return
                }
                if request.startMs == nil {
                    request.startMs = YouTubeProgressStore.resumeMs(for: videoID)
                }
            }
            var options = makeLoadOptions()
            options.autoplay = !paused
            beginLoad(url: stream.url, options: options, reportStart: true)
        } catch {
            guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
            AppLog.warn("youtube", "playback retry failed: \(error.localizedDescription)")
            failure = L("This YouTube video didn't play.")
            reloadingQuality = false
            waiting = false
        }
    }

    /// Relance le même flux live après une erreur (sans recreer le modèle).
    /// Le timeout a déjà libéré le créneau : `reopenPlayback` en reprend un, sans second `close`.
    func retryLiveLoad() {
        guard isLive, !stopped else { return }
        if request.item.isChannel,
           !IPTVStore.shared.canReopenPlayback(owner: request.iptvPlaybackOwner) {
            return
        }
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
        _ = advanceLoadGeneration()
        let generation = loadGeneration
        let channelID = request.item.id
        let requestID = request.id
        let previousOwner = request.iptvPlaybackOwner
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        recoveryTask?.cancel()
        engine.stop()
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        loadTask = Task { [weak self] in
            let result = await IPTVStore.shared.reopenPlayback(channelId: channelID)
            guard let self else {
                if let acquisition = result.acquisition {
                    IPTVStore.shared.endPlayback(owner: acquisition.owner)
                }
                return
            }
            guard !Task.isCancelled,
                  generation == self.loadGeneration,
                  !self.stopped,
                  self.request.id == requestID,
                  self.request.item.id == channelID,
                  self.request.iptvPlaybackOwner == previousOwner
            else {
                if let acquisition = result.acquisition {
                    IPTVStore.shared.endPlayback(owner: acquisition.owner)
                }
                return
            }
            if let acquisition = result.acquisition {
                guard IPTVStore.shared.isCurrentReopenResult(result) else {
                    IPTVStore.shared.endPlayback(owner: acquisition.owner)
                    return
                }
                self.request.iptvPlaybackOwner = acquisition.owner
                self.beginLoad(url: url, options: options, reportStart: false)
                return
            }
            guard IPTVStore.shared.canDisplayReopenFailure(
                result,
                previousOwner: previousOwner
            ) else {
                return
            }
            self.failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
        }
    }
}
