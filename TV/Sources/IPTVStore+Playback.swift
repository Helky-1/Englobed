import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - Playback / barrier

extension IPTVStore {
    func beginPlayback(trigger: IPTVPlayTrigger = .confirmedSelection, providerId: String) async -> Bool {
        guard trigger == .confirmedSelection else { return false }
        if lease.begin(providerId: providerId) == .alreadyHeld {
            logZap("begin", fields: "wait=0ms reuse=1")
            return true
        }
        let breaker = circuitBreaker(for: providerId)
        guard await breaker.allowRequest() else {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                error: .circuitOpen
            )
            isChangingChannel = false
            ZapPhaseModel.shared.set(.idle)
            logZap("begin", fields: "wait=0ms denied=breaker")
            return false
        }

        let maxConn = maxConnectionsByProvider[providerId]
            ?? barriers[providerId]?.maxConnections
            ?? 1
        let deadline = Date().addingTimeInterval(Self.barrierWaitLimit)
        let entered = Date()
        var waited = false

        while true {
            var barrier = barriers[providerId] ?? IPTVConnectionBarrier(maxConnections: maxConn)
            barrier.maxConnections = maxConn
            if barrier.open(trigger: trigger) {
                barriers[providerId] = barrier
                lease.didOpen(providerId: providerId)
                activePlaybackProviderId = providerId
                if waited { isChangingChannel = false }
                let waitMs = Int(Date().timeIntervalSince(entered) * 1000)
                logZap("begin", fields: "wait=\(waitMs)ms")
                return true
            }

            guard let wait = barrier.secondsUntilAvailable(), wait > 0 else {
                barriers[providerId] = barrier
                isChangingChannel = false
                ZapPhaseModel.shared.set(.idle)
                lastPlayError = L("Live TV is busy. Try again in a moment.")
                let waitMs = Int(Date().timeIntervalSince(entered) * 1000)
                logZap("begin", fields: "wait=\(waitMs)ms denied=busy")
                return false
            }

            let remaining = deadline.timeIntervalSince(Date())
            if remaining <= 0 {
                barriers[providerId] = barrier
                isChangingChannel = false
                ZapPhaseModel.shared.set(.idle)
                lastPlayError = L("Live TV is busy. Try again in a moment.")
                let waitMs = Int(Date().timeIntervalSince(entered) * 1000)
                logZap("begin", fields: "wait=\(waitMs)ms denied=busy")
                return false
            }

            waited = true
            isChangingChannel = true
            barriers[providerId] = barrier
            let sleepFor = min(wait, remaining)
            ZapPhaseModel.shared.set(.releasing(secondsLeft: Int(ceil(sleepFor))))
            try? await Task.sleep(for: .seconds(sleepFor))
            if Task.isCancelled {
                isChangingChannel = false
                ZapPhaseModel.shared.set(.idle)
                return false
            }
        }
    }

    /// Compat mono-source (utilise le provider de la lecture active ou le premier).
    func beginPlayback(trigger: IPTVPlayTrigger = .confirmedSelection) async -> Bool {
        if let active = activePlaybackProviderId {
            return await beginPlayback(trigger: trigger, providerId: active)
        }
        guard let first = IPTVProviderStore.enabledProviders.first else { return false }
        return await beginPlayback(trigger: trigger, providerId: first.id)
    }

    /// Idempotent : sans créneau tenu, no-op (pas de second `close`, même après un timeout).
    func endPlayback() {
        let releasing = isChangingChannel
        guard let providerId = lease.end() else {
            activePlaybackProviderId = nil
            isChangingChannel = false
            if !releasing { ZapPhaseModel.shared.set(.idle) }
            return
        }
        if var barrier = barriers[providerId] {
            barrier.close()
            barriers[providerId] = barrier
        }
        activePlaybackProviderId = nil
        isChangingChannel = false
        // Grâce en cours : la phase `releasing` reste jusqu’au tour suivant ou à l’annulation.
        if !releasing { ZapPhaseModel.shared.set(.idle) }
        logZap("release")
    }

    /// Ré-acquiert un créneau après erreur / retry (même provider que la chaîne).
    /// Si le créneau courant est déjà celui de ce provider, ne l’ouvre pas une seconde fois.
    func reopenPlayback(channelId: String) async -> Bool {
        let providerId = channel(id: channelId)?.providerId
            ?? activePlaybackProviderId
            ?? IPTVProviderStore.enabledProviders.first?.id
        guard let providerId, !providerId.isEmpty else {
            lastPlayError = L("This channel isn't available.")
            return false
        }
        if lease.begin(providerId: providerId) == .needsOpen {
            // Nouveau essai utilisateur : le budget « max connections » et le repli HLS repartent.
            maxConnectionRecoveries = 0
            liveDidFallback = false
            liveFallbackClaimed = false
        }
        let opened = await beginPlayback(trigger: .confirmedSelection, providerId: providerId)
        if opened { ZapPhaseModel.shared.set(.connecting) }
        return opened
    }

    /// Succès lecture → réarme le coupe-circuit **lecture** et mémorise le format qui a démarré.
    func notePlaybackSuccess(channelId: String? = nil) {
        let providerId = channelId.flatMap { channel(id: $0)?.providerId }
            ?? activePlaybackProviderId
        guard let providerId else { return }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        if kind == .xtream {
            IPTVStreamFormatPreference.remember(liveFormat, providerId: providerId)
        }
        let breaker = circuitBreaker(for: providerId)
        Task { await breaker.recordSuccess() }
    }

    /// Échec d’ouverture de flux : trip breaker si 429/509/403 / max connections, puis libère le créneau.
    /// Pose toujours `lastPlayError` avec le code (HTTP / moteur) pour l’UI player.
    func handleStreamOpenFailure(channelId: String, message: String) {
        let providerId = channel(id: channelId)?.providerId ?? activePlaybackProviderId
        if let signal = IPTVStreamBanSignal.classify(message: message) {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                technical: message
            )
            if let providerId {
                let breaker = circuitBreaker(for: providerId)
                let status = signal.statusCode
                let retry = signal.retryAfter
                let force = signal.isMaxConnections
                Task {
                    await breaker.recordFailure(
                        statusCode: status,
                        retryAfter: retry,
                        forceOpen: force || status != nil
                    )
                }
            }
        } else {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("This channel didn't play."),
                technical: message
            )
        }
        endPlayback()
        endZapTrace()
        ZapPhaseModel.shared.set(.idle)
    }

    /// Première erreur « max connections » à l’ouverture : libère, attend 3 s au total, reprend une fois.
    /// Ne trippe pas le breaker lecture — seulement si l’appelant constate un second échec.
    func retryAfterMaxConnectionsIfNeeded(channelId: String, message: String) async -> Bool {
        guard IPTVStreamBanSignal.classify(message: message)?.isMaxConnections == true else { return false }
        guard IPTVMaxConnectionRetry.allowsAnotherAttempt(previousAttempts: maxConnectionRecoveries) else {
            return false
        }
        let providerId = channel(id: channelId)?.providerId ?? activePlaybackProviderId ?? ""
        guard !providerId.isEmpty else { return false }
        maxConnectionRecoveries += 1
        let releasedAt = Date()
        endPlayback()
        let wait = IPTVMaxConnectionRetry.remainingWait(
            elapsedSinceRelease: Date().timeIntervalSince(releasedAt)
        )
        if wait > 0 {
            isChangingChannel = true
            ZapPhaseModel.shared.set(.releasing(secondsLeft: Int(ceil(wait))))
            AppLog.info("iptv", "zap max-connections-retry wait=\(Int(wait * 1000))ms")
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled {
                isChangingChannel = false
                ZapPhaseModel.shared.set(.idle)
                return false
            }
        }
        let ok = await beginPlayback(trigger: .confirmedSelection, providerId: providerId)
        if ok {
            ZapPhaseModel.shared.set(.connecting)
        } else {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
        return ok
    }

    /// Sonde 8 s uniquement pour un TS Xtream en mode auto, créneau déjà tenu, pas encore replié.
    func shouldProbeTS(channelId: String) -> Bool {
        _ = channelId
        return lease.holdsSlot && liveAllowsHLSFallback && liveFormat == .ts && !liveDidFallback
    }

    /// URL HLS sur le créneau déjà tenu. `nil` si ban, M3U, format forcé, ou repli déjà fait.
    func hlsFallbackURL(channelId: String, failureMessage: String?) async -> URL? {
        let ban = failureMessage.flatMap { IPTVStreamBanSignal.classify(message: $0) } != nil
        let preference: IPTVFormatFallback.Preference = liveAllowsHLSFallback ? .auto : (liveFormat == .hls ? .hls : .ts)
        let step = IPTVFormatFallback.decide(
            preference: preference,
            remembered: liveFormat == .hls ? .hls : .ts,
            attempt: liveDidFallback ? 2 : 1,
            failureIsBan: ban
        )
        guard case .retryHLS = step else { return nil }
        guard lease.holdsSlot, !liveDidFallback, !liveFallbackClaimed else { return nil }
        guard let channel = channel(id: channelId) else { return nil }
        let providerId = channel.providerId.isEmpty ? (activePlaybackProviderId ?? "") : channel.providerId
        guard !providerId.isEmpty, let service = services[providerId] else { return nil }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        guard kind == .xtream else { return nil }
        liveFallbackClaimed = true
        do {
            let url = try await service.playbackURL(for: channel, format: .hls)
            logZap("url", fields: "host=\(url.host ?? "?") format=hls fallback=1")
            return url
        } catch {
            liveFallbackClaimed = false
            AppLog.warn("iptv", "hls fallback URL failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// L’appelant a vraiment relancé l’URL HLS (même créneau).
    func commitLiveFormatHLS() {
        liveDidFallback = true
        liveFormat = .hls
    }

    /// L’URL HLS a été calculée puis jetée (zap, annulation). Le repli reste disponible.
    func releaseLiveFormatClaim() {
        if !liveDidFallback { liveFallbackClaimed = false }
    }

    /// Préférence format live (pour `LiveReconnectPolicy`) — pas de secret.
    var liveReconnectPreference: LiveReconnectPolicy.Format {
        switch IPTVStreamFormatPreference.current {
        case .auto: return .auto
        case .ts: return .ts
        case .hls: return .hls
        }
    }

    /// Ban / max-connections (429, 509, 403…) — pas de reprise mid-stream.
    func isStreamBanSignal(_ message: String) -> Bool {
        IPTVStreamBanSignal.classify(message: message) != nil
    }

    /// URL de reprise sur le **créneau déjà tenu** (pas de second `open` / `beginPlayback`).
    func reconnectPlaybackURL(channelId: String, format: LiveReconnectPolicy.Format) async -> URL? {
        guard lease.holdsSlot else { return nil }
        guard let channel = channel(id: channelId) else { return nil }
        let providerId = channel.providerId.isEmpty
            ? (activePlaybackProviderId ?? "")
            : channel.providerId
        guard !providerId.isEmpty, let service = services[providerId] else { return nil }
        let concrete: IPTVStreamFormat = (format == .hls) ? .hls : .ts
        do {
            let url = try await service.playbackURL(for: channel, format: concrete)
            liveFormat = concrete
            if concrete == .hls {
                liveDidFallback = true
                liveFallbackClaimed = true
            }
            logZap("url", fields: "host=\(url.host ?? "?") format=\(concrete.rawValue) reconnect=1")
            return url
        } catch {
            AppLog.warn("iptv", "reconnect URL failed: \(error.localizedDescription)")
            return nil
        }
    }

}
