import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
// MARK: - Live / zap / reconnect

extension PlayerModel {
    func prepareLiveChannelSwitch() {
        guard canSwitchLiveChannel else { return }
        switchingLiveChannel = true
        recoveryTask?.cancel()
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        stallWatch?.cancel()
        stallWatch = nil
        stopProgressTicks()
        extrasTask?.cancel()
        stopTwitchAdMonitor(restoreVolume: true)
        // Invalide la génération courante avant `stop` : le `.ended` ne ferme pas l’écran.
        _ = advanceLoadGeneration()
        committedGeneration = 0
        started = false
        livePlaybackEstablished = false
        liveStableBeganAt = nil
        // Handoff : ferme la session/réseau, garde HDMI + host/vue liés pour le prochain `load`.
        // (`finalTeardown` reste false — défaut = `resetDisplayCriteria` — pour ne pas détruire la surface.)
        engine.stop(resetDisplayCriteria: false)
        if let owner = request.iptvPlaybackOwner {
            IPTVStore.shared.endPlayback(owner: owner)
        }
        IPTVStore.shared.logZap("closed", fields: "soft=1")
        failure = nil
        finished = false
        waiting = true
        didLogFirstFrame = false
        recoveryGeneration = nil
        liveReconnectAttempt = 0
        audioTracks = []
        subtitleTracks = []
        activeAudio = nil
        activeSubtitle = nil
        overlay.clear()
    }

    func captureZapFreezeFrame(generation: UInt64) async {
        guard !stopped, generation == loadGeneration else { return }
        zapFreezeCaptureID &+= 1
        let captureID = zapFreezeCaptureID
        isCapturingZapFreeze = true
        defer {
            if captureID == zapFreezeCaptureID {
                isCapturingZapFreeze = false
            }
        }
        captureViewHierarchyZapFreezeFrame()
        let captured = await engine.captureDisplayedFrame()
        guard !Task.isCancelled, captureID == zapFreezeCaptureID, let captured,
              generation == loadGeneration, !stopped else {
            return
        }
        let image = UIImage(cgImage: captured.image)
        guard image.size.width > 1, image.size.height > 1 else { return }
        zapFreezeImage = image
        applyZapFreezeToBoundView(image)
    }

    private func captureViewHierarchyZapFreezeFrame() {
        guard let view = boundVideoView, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = view.window?.screen.scale ?? 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds, format: format)
        let image = renderer.image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
        guard image.size.width > 1, image.size.height > 1 else { return }
        zapFreezeImage = image
        // Appliquer tout de suite (avant `engine.stop`) — SwiftUI peut peindre trop tard.
        applyZapFreezeToBoundView(image)
    }

    func clearZapFreezeFrame() {
        guard zapFreezeImage != nil else { return }
        zapFreezeImage = nil
        applyZapFreezeToBoundView(nil)
    }

    func applyZapFreezeToBoundView(_ image: UIImage?) {
        guard let video = boundVideoView,
              let freeze = video.superview?.viewWithTag(1002) as? UIImageView else { return }
        freeze.image = image
        freeze.isHidden = image == nil
    }

    /// Reprend sur une nouvelle chaîne en réutilisant moteur, vue et `bag` (créneau déjà tenu).
    func switchLiveChannel(to request: PlayRequest) -> Bool {
        guard !stopped, request.item.isChannel else {
            switchingLiveChannel = false
            return false
        }
        let resolved = request.source.path.flatMap(URL.init(string:))
        guard let url = resolved, isPlayablePlaybackURL(url) else {
            markChannelSwitchFailed(L("This channel didn't play."))
            return false
        }
        self.request = request
        overview = request.item.overview
        startupPlan = LiveStartupPlan.make(
            isChannel: true, isTrailer: false, hasStremioAuth: false
        )
        iptvUserAgent = Self.storedIPTVUserAgent()
        nativeHLSFallbackActive = false
        let options = makeLoadOptions()
        liveLoadOptions = options
        switchingLiveChannel = false
        beginLoad(url: url, options: options, reportStart: false)
        return true
    }

    /// Échec après `prepareLiveChannelSwitch` (URL / barrière) — garde le modèle pour un prochain zap.
    func markChannelSwitchFailed(_ message: String) {
        switchingLiveChannel = false
        failure = message
        waiting = false
        started = false
        clearZapFreezeFrame()
    }

    private static func storedIPTVUserAgent() -> String {
        let custom = Preferences.dictionary(.englobedPrefsCustom) as? [String: String]
        return custom?["iptv.userAgent"] ?? ""
    }

    static func storedLiveStability() -> LiveStabilityProfile {
        let custom = Preferences.dictionary(.englobedPrefsCustom) as? [String: String]
        let raw = custom?["iptv.liveStability"] ?? LiveStabilityProfile.balanced.rawValue
        return LiveStabilityProfile(rawValue: raw) ?? .balanced
    }

    static func storedLocalFlag(_ key: String) -> Bool {
        let custom = Preferences.dictionary(.englobedPrefsCustom) as? [String: String]
        return custom?[key] == "1"
    }

    var liveIngestOptIn: Bool {
        if request.item.isTwitchStream {
            return Self.storedLocalFlag("twitch.engineLiveIngest")
        }
        if request.isYouTubePlayback {
            return Self.storedLocalFlag("youtube.engineLiveIngest")
        }
        return false
    }

    func fallbackToNativeHLS(
        url: URL,
        options: LoadOptions,
        reportStart: Bool,
        generation: UInt64,
        error: Error
    ) -> Bool {
        guard generation == loadGeneration, !stopped, !Task.isCancelled else { return false }
        guard LiveHLSFallbackPolicy.shouldFallback(
            isLive: isLive,
            ingestOptIn: liveIngestOptIn,
            fallbackAlreadyActive: nativeHLSFallbackActive,
            nativeRemoteHLS: options.nativeRemoteHLS,
            compatibilityFailure: Self.isNativeHLSCompatibilityFailure(error)
        ) else {
            return false
        }
        nativeHLSFallbackActive = true
        var fallback = options
        fallback.nativeRemoteHLS = true
        liveLoadOptions = fallback
        AppLog.warn(
            "player",
            "live ingest fallback to native HLS error=\(AppLog.redact(String(describing: error)))"
        )
        beginLoad(url: url, options: fallback, reportStart: reportStart)
        return true
    }

    private static func isNativeHLSCompatibilityFailure(_ error: Error) -> Bool {
        if let ingestError = error as? HLSIngestError {
            switch ingestError {
            case .unsupportedSegmentFormat, .ingestStalled, .demuxedAudioNotSupported:
                return true
            default:
                return false
            }
        }
        let fallbackCodes = [
            HLSIngestError.unsupportedSegmentFormat.errorCode,
            HLSIngestError.ingestStalled.errorCode,
            HLSIngestError.demuxedAudioNotSupported.errorCode,
        ]
        var current: NSError? = error as NSError
        for _ in 0..<6 {
            guard let nsError = current else { return false }
            if nsError.domain == HLSIngestError.errorDomain,
               fallbackCodes.contains(nsError.code) {
                return true
            }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }

    func failOrRecoverLive(message: String, generation: UInt64) async {
        guard generation == loadGeneration, !stopped, !Task.isCancelled else { return }
        if recoveryGeneration == generation { return }
        recoveryGeneration = generation
        startupWatch?.cancel()
        startupWatch = nil
        stallWatch?.cancel()
        stallWatch = nil
        guard failure == nil else { return }
        guard let owner = request.iptvPlaybackOwner,
              IPTVStore.shared.isCurrentOwner(owner) else { return }
        let channelID = request.item.id

        // Session live déjà établie : reconnexion (créneau conservé), y compris après un `switchLiveURL`.
        if livePlaybackEstablished {
            await reconnectLiveAfterCutoff(
                issue: message,
                generation: generation,
                owner: owner,
                channelID: channelID
            )
            return
        }

        var currentOwner = owner
        let acquisition = await IPTVStore.shared.retryAfterMaxConnectionsIfNeeded(
            channelId: channelID,
            owner: currentOwner,
            message: message
        )
        if let acquisition {
            guard generation == loadGeneration, !stopped, !Task.isCancelled,
                  request.iptvPlaybackOwner == currentOwner,
                  IPTVStore.shared.isCurrentAcquisition(acquisition) else {
                IPTVStore.shared.endPlayback(owner: acquisition.owner)
                return
            }
            currentOwner = acquisition.owner
            request.iptvPlaybackOwner = currentOwner
            let url = activeLiveURL ?? request.source.path.flatMap(URL.init(string:))
            if let url {
                guard IPTVStore.shared.isCurrentOwner(currentOwner) else { return }
                switchLiveURL(url)
                return
            }
        }
        guard !Task.isCancelled, !stopped, generation == loadGeneration,
              request.iptvPlaybackOwner == currentOwner else { return }
        let fallback = await IPTVStore.shared.hlsFallbackURL(
            channelId: channelID,
            owner: currentOwner,
            failureMessage: message
        )
        if Task.isCancelled || stopped || generation != loadGeneration ||
           request.iptvPlaybackOwner != currentOwner {
            if fallback != nil {
                IPTVStore.shared.releaseLiveFormatClaim(owner: currentOwner)
            }
            return
        }
        if let fallback {
            guard IPTVStore.shared.commitLiveFormatHLS(owner: currentOwner) else { return }
            switchLiveURL(fallback)
            return
        }
        guard !Task.isCancelled, !stopped, generation == loadGeneration,
              request.iptvPlaybackOwner == currentOwner else { return }
        IPTVStore.shared.handleStreamOpenFailure(
            channelId: channelID,
            owner: currentOwner,
            message: message
        )
        failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
    }

    func armStallWatchdog() {
        stallWatch?.cancel()
        stallWatch = nil
        let phase = livePlaybackPhase(engine.playbackPhase)
        guard recoveryTask == nil,
              LivePlaybackPolicy.shouldArmStallWatchdog(
                  phase: phase,
                  isChannel: request.item.isChannel,
                  isLive: isLive,
                  hasEstablishedPlayback: livePlaybackEstablished,
                  hasFailure: failure != nil
              )
        else {
            return
        }
        let generation = loadGeneration
        stallWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(LivePlaybackPolicy.stallWatchdogSeconds))
            guard let self, !Task.isCancelled else { return }
            let currentPhase = self.livePlaybackPhase(self.engine.playbackPhase)
            guard generation == self.loadGeneration, self.waiting, self.failure == nil,
                  self.livePlaybackEstablished, !self.stopped, self.recoveryTask == nil,
                  LivePlaybackPolicy.shouldArmStallWatchdog(
                      phase: currentPhase,
                      isChannel: self.request.item.isChannel,
                      isLive: self.isLive,
                      hasEstablishedPlayback: self.livePlaybackEstablished,
                      hasFailure: self.failure != nil
                  )
            else {
                return
            }
            self.recoveryTask?.cancel()
            self.recoveryTask = Task { @MainActor in
                await self.failOrRecoverLive(message: "stall watchdog", generation: generation)
            }
        }
    }

    func isCurrentLiveRecovery(
        generation: UInt64,
        owner: IPTVPlaybackLease.Owner
    ) -> Bool {
        generation == loadGeneration && !stopped && !Task.isCancelled
            && request.iptvPlaybackOwner == owner
            && IPTVStore.shared.isCurrentOwner(owner)
    }

    /// Reprise mid-stream : freeze + phase reconnecting, **sans** `endPlayback` tant que `.retry`.
    func reconnectLiveAfterCutoff(
        issue: String,
        generation: UInt64,
        owner: IPTVPlaybackLease.Owner,
        channelID: String
    ) async {
        finished = false
        await captureZapFreezeFrame(generation: generation)
        guard isCurrentLiveRecovery(generation: generation, owner: owner) else { return }

        let ban = IPTVStore.shared.isStreamBanSignal(issue)
        let preference = IPTVStore.shared.liveReconnectPreference

        while isCurrentLiveRecovery(generation: generation, owner: owner), failure == nil {
            let online = NetworkReachability.shared.isOnline
            let stable = liveStableBeganAt.map { Date().timeIntervalSince($0) } ?? 0
            if stable >= LiveReconnectPolicy.stableResetSeconds {
                liveReconnectAttempt = 0
            }
            let nextAttempt = liveReconnectAttempt + 1
            let decision = LiveReconnectPolicy.decide(
                attempt: nextAttempt,
                stableSeconds: stable,
                banSignal: ban,
                networkOnline: online,
                format: preference
            )

            switch decision {
            case .giveUp:
                AppLog.warn(
                    "player",
                    "live reconnect giveUp attempt=\(nextAttempt) format=\(preference.rawValue) issue=\(AppLog.redact(issue))"
                )
                livePlaybackEstablished = false
                liveReconnectAttempt = 0
                liveStableBeganAt = nil
                ZapPhaseModel.shared.set(.idle)
                clearZapFreezeFrame()
                IPTVStore.shared.handleStreamOpenFailure(
                    channelId: channelID,
                    owner: owner,
                    message: issue
                )
                failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                return

            case .retry(let delay, let format):
                let displayAttempt = stable >= LiveReconnectPolicy.stableResetSeconds ? 1 : nextAttempt
                ZapPhaseModel.shared.set(
                    .reconnecting(attempt: displayAttempt, total: LiveReconnectPolicy.maxAttempts)
                )
                AppLog.info(
                    "player",
                    "live reconnect attempt=\(displayAttempt)/\(LiveReconnectPolicy.maxAttempts) after=\(Int(delay))s format=\(format.rawValue) online=\(online ? 1 : 0) issue=\(AppLog.redact(issue))"
                )

                // Hors ligne : attendre le réseau sans consommer l’essai, puis tentative immédiate.
                if !online {
                    await waitUntilNetworkOnline(generation: generation, owner: owner)
                    guard isCurrentLiveRecovery(generation: generation, owner: owner) else { return }
                    liveReconnectAttempt = displayAttempt
                    liveStableBeganAt = nil
                    guard await switchLiveURLForReconnect(
                        format: format,
                        generation: generation,
                        owner: owner,
                        channelID: channelID
                    ) else {
                        return
                    }
                    return
                }

                liveReconnectAttempt = displayAttempt
                liveStableBeganAt = nil
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard isCurrentLiveRecovery(generation: generation, owner: owner) else { return }

                // Coupure réseau pendant le backoff → retour en ligne = enchaîner sans nouveau délai.
                if !NetworkReachability.shared.isOnline {
                    await waitUntilNetworkOnline(generation: generation, owner: owner)
                    guard isCurrentLiveRecovery(generation: generation, owner: owner) else { return }
                }

                guard await switchLiveURLForReconnect(
                    format: format,
                    generation: generation,
                    owner: owner,
                    channelID: channelID
                ) else {
                    return
                }
                return
            }
        }
    }

    func switchLiveURLForReconnect(
        format: LiveReconnectPolicy.Format,
        generation: UInt64,
        owner: IPTVPlaybackLease.Owner,
        channelID: String
    ) async -> Bool {
        let url = await IPTVStore.shared.reconnectPlaybackURL(
            channelId: channelID,
            owner: owner,
            format: format
        )
        guard isCurrentLiveRecovery(generation: generation, owner: owner) else { return false }
        guard let url else {
            AppLog.warn("player", "live reconnect URL missing format=\(format.rawValue)")
            livePlaybackEstablished = false
            liveReconnectAttempt = 0
            ZapPhaseModel.shared.set(.idle)
            clearZapFreezeFrame()
            IPTVStore.shared.handleStreamOpenFailure(
                channelId: channelID,
                owner: owner,
                message: "reconnect url failed"
            )
            failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
            return false
        }
        switchLiveURL(url)
        return true
    }

    func waitUntilNetworkOnline(
        generation: UInt64,
        owner: IPTVPlaybackLease.Owner
    ) async {
        while !NetworkReachability.shared.isOnline {
            try? await Task.sleep(for: .milliseconds(250))
            if !isCurrentLiveRecovery(generation: generation, owner: owner) { return }
        }
    }

    /// Présélectionne l’audio français s’il existe, sinon laisse la piste par défaut du flux.
    func preferFrenchAudioIfAvailable() {
        let french = audioTracks.first { track in
            let code = (track.language ?? "").lowercased()
            return code.hasPrefix("fr") || code == "fre" || code == "fra"
        }
        if let french {
            engine.selectAudioTrack(index: french.id)
        }
    }
}
