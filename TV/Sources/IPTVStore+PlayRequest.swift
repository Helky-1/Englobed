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

    func resolvePlayRequest(for item: MediaItem) async -> PlayRequest? {
        let resolutionID = makePlayRequestPrefetchResolutionID()
        guard item.isChannel, let channel = channel(id: item.id) else { return nil }
        let providerId = channel.providerId.isEmpty
            ? (IPTVProviderStore.enabledProviders.first?.id ?? "")
            : channel.providerId
        let preparation = resolvedLiveFormat(providerId: providerId)
        do {
            return try await buildPlayRequest(
                item: item,
                channel: channel,
                format: preparation.format,
                resolutionID: resolutionID,
                owner: nil
            )
        } catch let error as IPTVError {
            applyPlayURLError(
                error,
                providerId: providerId,
                resolutionID: resolutionID,
                owner: nil,
                releaseLease: false
            )
            return nil
        } catch {
            applyPlayURLFailure(
                error,
                providerId: providerId,
                resolutionID: resolutionID,
                owner: nil,
                releaseLease: false
            )
            return nil
        }
    }

    func makePlayRequest(for item: MediaItem, prefetched: PlayRequest? = nil) async -> PlayRequest? {
        invalidatePlayRequestPrefetch()
        let resolutionID = makePlayRequestResolutionID()
        lastPlayError = nil
        if zapEpoch == nil { markZapStart() }
        guard item.isChannel, let channel = channel(id: item.id) else {
            if isCurrentPlayRequest(resolutionID) {
                lastPlayError = L("This channel isn't available.")
                endZapTrace()
                ZapPhaseModel.shared.set(.idle)
            }
            return nil
        }
        let providerId = channel.providerId.isEmpty
            ? (IPTVProviderStore.enabledProviders.first?.id ?? "")
            : channel.providerId
        let owner = makePlaybackOwner()
        prepareLiveFormat(providerId: providerId)
        let opened = await beginPlayback(
            trigger: .confirmedSelection,
            owner: owner,
            providerId: providerId
        )
        guard opened else {
            if isCurrentPlayRequest(resolutionID), isLatestPlaybackOwner(owner) {
                endZapTrace()
                ZapPhaseModel.shared.set(.idle)
            }
            endPlayback(owner: owner)
            return nil
        }
        guard isCurrentPlayRequest(resolutionID), isCurrentOwner(owner), !Task.isCancelled else {
            endPlayback(owner: owner)
            return nil
        }
        ZapPhaseModel.shared.set(.connecting)
        if let prefetched,
           prefetched.item.id == item.id,
           prefetched.iptvLiveFormat == liveFormat,
           let path = prefetched.source.path,
           !path.isEmpty {
            logZap("url", fields: "host=\(URL(string: path)?.host ?? "?") format=\(liveFormat.rawValue) prefetched=1")
            RecentChannels.note(channel.id)
            ZapHistory.note(channel.id)
            ensureZapWorkspace(containing: channel.id)
            var request = prefetched
            request.iptvPlaybackOwner = owner
            request.iptvLiveFormat = liveFormat
            return request
        }
        do {
            let request = try await buildPlayRequest(
                item: item,
                channel: channel,
                format: liveFormat,
                resolutionID: resolutionID,
                owner: owner
            )
            guard isCurrentPlayRequest(resolutionID), isCurrentOwner(owner), !Task.isCancelled else {
                endPlayback(owner: owner)
                return nil
            }
            return request
        } catch let error as IPTVError {
            applyPlayURLError(
                error,
                providerId: providerId,
                resolutionID: resolutionID,
                owner: owner,
                releaseLease: true
            )
            return nil
        } catch {
            applyPlayURLFailure(
                error,
                providerId: providerId,
                resolutionID: resolutionID,
                owner: owner,
                releaseLease: true
            )
            return nil
        }
    }

    func buildPlayRequest(
        item: MediaItem,
        channel: IPTVChannel,
        format: IPTVStreamFormat,
        resolutionID: UUID,
        owner: IPTVPlaybackLease.Owner?
    ) async throws -> PlayRequest {
        let url = try await playbackURL(for: channel, format: format)
        guard !Task.isCancelled else { throw CancellationError() }
        if let owner {
            guard isCurrentPlayRequest(resolutionID), isCurrentOwner(owner), lease.holdsSlot else {
                throw CancellationError()
            }
        } else {
            guard IPTVPrefetchPolicy.shouldApplySuccess(
                resolutionID: resolutionID,
                latestResolutionID: latestPlayRequestPrefetchResolutionID,
                cancelled: Task.isCancelled
            ) else {
                throw CancellationError()
            }
        }
        logZap("url", fields: "host=\(url.host ?? "?") format=\(format.rawValue)")
        var enriched = item
        if enriched.name == nil { enriched.name = channel.name }
        if let logo = channel.logoURL?.absoluteString {
            enriched.imageTags = ["primary": logo]
        }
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
        var request = PlayRequest(item: enriched, source: source, playSessionId: nil, startMs: nil)
        request.iptvPlaybackOwner = owner
        request.iptvLiveFormat = format
        return request
    }

    func applyPlayURLError(
        _ error: IPTVError,
        providerId: String,
        resolutionID: UUID,
        owner: IPTVPlaybackLease.Owner?,
        releaseLease: Bool
    ) {
        if releaseLease { endPlayback(owner: owner) }
        guard isCurrentResolution(resolutionID, owner: owner), !Task.isCancelled else { return }
        switch error {
        case .circuitOpen:
            if releaseLease {
                lastPlayError = IPTVPlayFailureDisplay.compose(
                    friendly: L("Too many requests. Try again shortly."),
                    error: error
                )
            }
        case .httpStatus(let code) where IPTVStreamBanSignal.isImmediateTripStatus(code):
            if releaseLease {
                lastPlayError = IPTVPlayFailureDisplay.compose(
                    friendly: L("Too many requests. Try again shortly."),
                    error: error
                )
            }
            if let event = breakerEvent(
                for: error,
                resolutionID: resolutionID,
                owner: owner
            ) {
                enqueueBreakerEvent(
                    event,
                    providerId: providerId,
                    owner: owner,
                    resolutionID: resolutionID
                )
            }
        default:
            if releaseLease {
                lastPlayError = IPTVPlayFailureDisplay.compose(
                    friendly: L("This channel didn't play."),
                    error: error
                )
            }
        }
        AppLog.warn("iptv", "play URL failed: \(error.localizedDescription)")
        if releaseLease {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
    }

    func applyPlayURLFailure(
        _ error: Error,
        providerId: String,
        resolutionID: UUID,
        owner: IPTVPlaybackLease.Owner?,
        releaseLease: Bool
    ) {
        if releaseLease { endPlayback(owner: owner) }
        guard isCurrentResolution(resolutionID, owner: owner), !Task.isCancelled else { return }
        let detail = error.localizedDescription
        if IPTVStreamBanSignal.classify(message: detail) != nil {
            if releaseLease {
                lastPlayError = IPTVPlayFailureDisplay.compose(
                    friendly: L("Too many requests. Try again shortly."),
                    technical: detail
                )
            }
            if let event = breakerEvent(
                for: error,
                resolutionID: resolutionID,
                owner: owner
            ) {
                enqueueBreakerEvent(
                    event,
                    providerId: providerId,
                    owner: owner,
                    resolutionID: resolutionID
                )
            }
        } else if releaseLease {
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

    private func resolvedLiveFormat(
        providerId: String
    ) -> (format: IPTVStreamFormat, allowsHLSFallback: Bool) {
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
        let format: IPTVStreamFormat
        switch IPTVFormatFallback.decide(
            preference: preference,
            remembered: rememberedResolved,
            attempt: 0,
            failureIsBan: false
        ) {
        case .open(.hls): format = .hls
        case .open(.ts), .retryHLS, .stop: format = .ts
        }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        return (format: format, allowsHLSFallback: pref == .auto && kind == .xtream && format == .ts)
    }

    func prepareLiveFormat(providerId: String) {
        maxConnectionRecoveries = 0
        liveDidFallback = false
        liveFallbackClaimed = false
        let preparation = resolvedLiveFormat(providerId: providerId)
        liveFormat = preparation.format
        liveAllowsHLSFallback = preparation.allowsHLSFallback
    }
}
