import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - Play request

extension IPTVStore {
    func playbackURL(for channel: IPTVChannel, format: IPTVStreamFormat = .auto) async throws -> URL {
        let providerId = channel.providerId
        guard let service = services[providerId] ?? services.values.first else {
            throw IPTVError.incompleteCredentials
        }
        return try await service.playbackURL(for: channel, format: format)
    }

    /// Résout l’URL live **sans** prendre le créneau — prefetch pendant le debounce zap.
    /// Ne pas ouvrir de flux avec le résultat tant que `beginPlayback` / `makePlayRequest` n’a pas suivi.
    func resolvePlayRequest(for item: MediaItem) async -> PlayRequest? {
        lastPlayError = nil
        guard item.isChannel, let channel = channel(id: item.id) else {
            lastPlayError = L("This channel isn't available.")
            return nil
        }
        let providerId = channel.providerId.isEmpty
            ? (IPTVProviderStore.enabledProviders.first?.id ?? "")
            : channel.providerId
        prepareLiveFormat(providerId: providerId)
        do {
            return try await buildPlayRequest(item: item, channel: channel)
        } catch let error as IPTVError {
            applyPlayURLError(error, providerId: providerId, releaseLease: false)
            return nil
        } catch {
            applyPlayURLFailure(error, providerId: providerId, releaseLease: false)
            return nil
        }
    }

    /// Prend le créneau puis renvoie une `PlayRequest`. Si `prefetched` cible le même id, réutilise son URL.
    func makePlayRequest(for item: MediaItem, prefetched: PlayRequest? = nil) async -> PlayRequest? {
        lastPlayError = nil
        if zapEpoch == nil { markZapStart() }
        guard item.isChannel, let channel = channel(id: item.id) else {
            lastPlayError = L("This channel isn't available.")
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
            return nil
        }
        let providerId = channel.providerId.isEmpty
            ? (IPTVProviderStore.enabledProviders.first?.id ?? "")
            : channel.providerId
        prepareLiveFormat(providerId: providerId)
        guard await beginPlayback(trigger: .confirmedSelection, providerId: providerId) else {
            // `lastPlayError` déjà posé (breaker / barrière / timeout 8 s).
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
            return nil
        }
        ZapPhaseModel.shared.set(.connecting)
        if let prefetched,
           prefetched.item.id == item.id,
           let path = prefetched.source.path,
           !path.isEmpty {
            logZap("url", fields: "host=\(URL(string: path)?.host ?? "?") format=\(liveFormat.rawValue) prefetched=1")
            RecentChannels.note(channel.id)
            ZapHistory.note(channel.id)
            ensureZapWorkspace(containing: channel.id)
            return prefetched
        }
        do {
            return try await buildPlayRequest(item: item, channel: channel)
        } catch let error as IPTVError {
            applyPlayURLError(error, providerId: providerId, releaseLease: true)
            return nil
        } catch {
            applyPlayURLFailure(error, providerId: providerId, releaseLease: true)
            return nil
        }
    }

    func buildPlayRequest(
        item: MediaItem,
        channel: IPTVChannel
    ) async throws -> PlayRequest {
        let url = try await playbackURL(for: channel, format: liveFormat)
        logZap("url", fields: "host=\(url.host ?? "?") format=\(liveFormat.rawValue)")
        var enriched = item
        if enriched.name == nil { enriched.name = channel.name }
        if let logo = channel.logoURL?.absoluteString {
            enriched.imageTags = ["primary": logo]
        }
        // EPG ponctuel (now) déjà en cache si prefetché — pas de fetch bloquant ici.
        if let now = nowAndNext(for: channel.id).now {
            enriched.currentProgram = Programme(
                id: now.id,
                name: now.title,
                episodeTitle: nil,
                startDate: ISO8601DateFormatter().string(from: now.start),
                endDate: ISO8601DateFormatter().string(from: now.end)
            )
            if enriched.overview == nil { enriched.overview = now.summary }
        }
        let source = MediaSource(
            id: channel.id,
            name: channel.name,
            path: url.absoluteString,
            isInfiniteStream: true
        )
        RecentChannels.note(channel.id)
        ZapHistory.note(channel.id)
        ensureZapWorkspace(containing: channel.id)
        return PlayRequest(item: enriched, source: source, playSessionId: nil, startMs: nil)
    }

    func applyPlayURLError(_ error: IPTVError, providerId: String, releaseLease: Bool) {
        if releaseLease { endPlayback() }
        switch error {
        case .circuitOpen:
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                error: error
            )
        case .httpStatus(let code) where IPTVStreamBanSignal.isImmediateTripStatus(code):
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                error: error
            )
            let breaker = circuitBreaker(for: providerId)
            Task { await breaker.recordFailure(statusCode: code, retryAfter: nil, forceOpen: true) }
        default:
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("This channel didn't play."),
                error: error
            )
        }
        AppLog.warn("iptv", "play URL failed: \(error.localizedDescription)")
        // Prefetch (`releaseLease == false`) : ne pas clôturer la trace / phase zap.
        if releaseLease {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
    }

    func applyPlayURLFailure(_ error: Error, providerId: String, releaseLease: Bool) {
        if releaseLease { endPlayback() }
        let detail = error.localizedDescription
        if let signal = IPTVStreamBanSignal.classify(message: detail) {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                technical: detail
            )
            let breaker = circuitBreaker(for: providerId)
            Task {
                await breaker.recordFailure(
                    statusCode: signal.statusCode,
                    retryAfter: signal.retryAfter,
                    forceOpen: true
                )
            }
        } else {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("This channel didn't play."),
                technical: detail
            )
        }
        AppLog.warn("iptv", "play URL failed: \(detail)")
        if releaseLease {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
    }

    func prepareLiveFormat(providerId: String) {
        maxConnectionRecoveries = 0
        liveDidFallback = false
        liveFallbackClaimed = false
        let pref = IPTVStreamFormatPreference.current
        let remembered = IPTVStreamFormatPreference.remembered(providerId: providerId)
        let preference: IPTVFormatFallback.Preference = switch pref {
        case .auto: .auto
        case .ts: .ts
        case .hls: .hls
        }
        let rememberedResolved: IPTVFormatFallback.Resolved? = switch remembered {
        case .hls: .hls
        case .ts: .ts
        case .auto, nil: nil
        }
        switch IPTVFormatFallback.decide(
            preference: preference,
            remembered: rememberedResolved,
            attempt: 0,
            failureIsBan: false
        ) {
        case .open(.hls): liveFormat = .hls
        case .open(.ts), .retryHLS, .stop: liveFormat = .ts
        }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        liveAllowsHLSFallback = pref == .auto && kind == .xtream && liveFormat == .ts
    }
}
