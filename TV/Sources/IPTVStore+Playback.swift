import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - Playback / barrier

extension IPTVStore {
    func makePlaybackOwner() -> IPTVPlaybackLease.Owner {
        let owner = playbackOwnerGenerator.next()
        latestPlaybackOwner = owner
        breakerEventValidity.updatePlayback(owner: owner, providerId: nil)
        return owner
    }

    func invalidatePlaybackOwners() {
        _ = makePlaybackOwner()
    }

    func isLatestPlaybackOwner(_ owner: IPTVPlaybackLease.Owner?) -> Bool {
        guard let owner else { return false }
        return latestPlaybackOwner == owner
    }

    func isCurrentOwner(_ owner: IPTVPlaybackLease.Owner?) -> Bool {
        guard let owner, isLatestPlaybackOwner(owner) else { return false }
        return lease.isCurrentOwner(owner)
    }

    func canReopenPlayback(owner: IPTVPlaybackLease.Owner?) -> Bool {
        guard let owner else { return false }
        return lease.canReopen(owner: owner, latestOwner: latestPlaybackOwner)
    }

    func isCurrentAcquisition(_ acquisition: IPTVPlaybackAcquisition?) -> Bool {
        guard let acquisition else { return false }
        return lease.isCurrent(
            acquisition: acquisition,
            latestOwner: latestPlaybackOwner
        )
    }

    func isCurrentReopenResult(_ result: IPTVPlaybackReopenResult) -> Bool {
        result.isAcquisitionCurrent(
            lease: lease,
            latestOwner: latestPlaybackOwner
        )
    }

    func canDisplayReopenFailure(
        _ result: IPTVPlaybackReopenResult,
        previousOwner: IPTVPlaybackLease.Owner?
    ) -> Bool {
        result.isFailureCurrent(
            lease: lease,
            latestOwner: latestPlaybackOwner,
            previousOwner: previousOwner
        )
    }

    func makePlayRequestResolutionID() -> UUID {
        let id = UUID()
        latestPlayRequestResolutionID = id
        breakerEventValidity.updatePlayRequest(resolutionID: id)
        return id
    }

    func isCurrentPlayRequest(_ id: UUID) -> Bool {
        latestPlayRequestResolutionID == id
    }

    func makePlayRequestPrefetchResolutionID() -> UUID {
        let id = UUID()
        latestPlayRequestPrefetchResolutionID = id
        breakerEventValidity.updatePrefetch(resolutionID: id)
        return id
    }

    func isCurrentPlayRequestPrefetch(_ id: UUID) -> Bool {
        IPTVPrefetchPolicy.isCurrent(
            resolutionID: id,
            latestResolutionID: latestPlayRequestPrefetchResolutionID,
            cancelled: false
        )
    }

    func invalidatePlayRequestPrefetch() {
        latestPlayRequestPrefetchResolutionID = nil
        breakerEventValidity.updatePrefetch(resolutionID: nil)
    }

    func isCurrentResolution(
        _ id: UUID,
        owner: IPTVPlaybackLease.Owner?
    ) -> Bool {
        if let owner {
            return isCurrentPlayRequest(id) && isLatestPlaybackOwner(owner)
        }
        return isCurrentPlayRequestPrefetch(id)
    }

    private func closeBarrier(providerId: String) {
        guard var barrier = barriers[providerId] else { return }
        barrier.close()
        barriers[providerId] = barrier
    }

    private func releasePlayback(owner: IPTVPlaybackLease.Owner) {
        guard lease.isCurrentOwner(owner) else { return }
        let releasing = isChangingChannel
        let previousProviderId = lease.providerId
        let releasedProviderId = lease.end(owner: owner)
        if let releasedProviderId {
            closeBarrier(providerId: releasedProviderId)
        }
        if previousProviderId == nil || activePlaybackProviderId == previousProviderId {
            activePlaybackProviderId = nil
        }
        isChangingChannel = false
        if !releasing { ZapPhaseModel.shared.set(.idle) }
        if releasedProviderId != nil { logZap("release") }
    }

    func endCurrentPlayback() {
        guard let owner = lease.owner else { return }
        releasePlayback(owner: owner)
    }

    func endPlayback(owner: IPTVPlaybackLease.Owner?) {
        guard let owner, isLatestPlaybackOwner(owner) else { return }
        releasePlayback(owner: owner)
    }

    private func denyPlayback(
        owner: IPTVPlaybackLease.Owner,
        message: String,
        logField: String,
        entered: Date
    ) -> Bool {
        guard isCurrentOwner(owner) else { return false }
        releasePlayback(owner: owner)
        isChangingChannel = false
        ZapPhaseModel.shared.set(.idle)
        lastPlayError = message
        let waitMs = Int(Date().timeIntervalSince(entered) * 1000)
        logZap("begin", fields: "wait=\(waitMs)ms \(logField)")
        return false
    }

    func beginPlayback(
        trigger: IPTVPlayTrigger = .confirmedSelection,
        owner: IPTVPlaybackLease.Owner,
        providerId: String
    ) async -> Bool {
        guard trigger == .confirmedSelection, isLatestPlaybackOwner(owner) else { return false }
        breakerEventValidity.updatePlayback(owner: owner, providerId: providerId)
        switch lease.begin(owner: owner, providerId: providerId) {
        case .needsOpen:
            break
        case .alreadyHeld, .transfer:
            activePlaybackProviderId = providerId
            isChangingChannel = false
            logZap("begin", fields: "wait=0ms reuse=1")
            return true
        case .alreadyOpening, .providerMismatch, .superseded:
            return false
        case .replace(let previousProviderId):
            if let previousProviderId { closeBarrier(providerId: previousProviderId) }
            activePlaybackProviderId = nil
            isChangingChannel = false
            ZapPhaseModel.shared.set(.idle)
        }

        let breaker = circuitBreaker(for: providerId)
        let allowed = await breaker.allowRequest()
        guard isCurrentOwner(owner) else { return false }
        if Task.isCancelled {
            endPlayback(owner: owner)
            return false
        }
        let entered = Date()
        guard allowed else {
            return denyPlayback(
                owner: owner,
                message: IPTVPlayFailureDisplay.compose(
                    friendly: L("Too many requests. Try again shortly."),
                    error: .circuitOpen
                ),
                logField: "denied=breaker",
                entered: entered
            )
        }

        let maxConn = maxConnectionsByProvider[providerId]
            ?? barriers[providerId]?.maxConnections
            ?? 1
        let deadline = Date().addingTimeInterval(Self.barrierWaitLimit)
        var waited = false

        while true {
            guard isCurrentOwner(owner) else { return false }
            if Task.isCancelled {
                endPlayback(owner: owner)
                return false
            }
            var barrier = barriers[providerId] ?? IPTVConnectionBarrier(maxConnections: maxConn)
            barrier.maxConnections = maxConn
            if barrier.open(trigger: trigger) {
                barriers[providerId] = barrier
                guard lease.didOpen(owner: owner, providerId: providerId) else {
                    closeBarrier(providerId: providerId)
                    return false
                }
                activePlaybackProviderId = providerId
                if waited { isChangingChannel = false }
                let waitMs = Int(Date().timeIntervalSince(entered) * 1000)
                logZap("begin", fields: "wait=\(waitMs)ms")
                return true
            }

            guard let wait = barrier.secondsUntilAvailable(), wait > 0 else {
                barriers[providerId] = barrier
                return denyPlayback(
                    owner: owner,
                    message: L("Live TV is busy. Try again in a moment."),
                    logField: "denied=busy",
                    entered: entered
                )
            }

            let remaining = deadline.timeIntervalSince(Date())
            if remaining <= 0 {
                barriers[providerId] = barrier
                return denyPlayback(
                    owner: owner,
                    message: L("Live TV is busy. Try again in a moment."),
                    logField: "denied=busy",
                    entered: entered
                )
            }

            waited = true
            isChangingChannel = true
            barriers[providerId] = barrier
            let sleepFor = min(wait, remaining)
            ZapPhaseModel.shared.set(.releasing(secondsLeft: Int(ceil(sleepFor))))
            try? await Task.sleep(for: .seconds(sleepFor))
            if Task.isCancelled {
                endPlayback(owner: owner)
                return false
            }
            guard isCurrentOwner(owner) else { return false }
        }
    }

    func reopenPlayback(channelId: String) async -> IPTVPlaybackReopenResult {
        let providerId = channel(id: channelId)?.providerId
            ?? activePlaybackProviderId
            ?? lease.providerId
            ?? IPTVProviderStore.enabledProviders.first?.id
        guard let providerId, !providerId.isEmpty else {
            lastPlayError = L("This channel isn't available.")
            return IPTVPlaybackReopenResult(owner: nil, acquisition: nil)
        }
        let owner = makePlaybackOwner()
        maxConnectionRecoveries = 0
        liveDidFallback = false
        liveFallbackClaimed = false
        let opened = await beginPlayback(
            trigger: .confirmedSelection,
            owner: owner,
            providerId: providerId
        )
        let acquisition = IPTVPlaybackAcquisition(owner: owner, providerId: providerId)
        guard opened, isCurrentAcquisition(acquisition), !Task.isCancelled else {
            if opened { endPlayback(owner: owner) }
            return IPTVPlaybackReopenResult(owner: owner, acquisition: nil)
        }
        ZapPhaseModel.shared.set(.connecting)
        return IPTVPlaybackReopenResult(owner: owner, acquisition: acquisition)
    }

    func notePlaybackSuccess(channelId: String?, owner: IPTVPlaybackLease.Owner?) {
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return }
        let providerId = channelId.flatMap { channel(id: $0)?.providerId } ?? lease.providerId
        guard let providerId, providerId == lease.providerId else { return }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        if kind == .xtream {
            IPTVStreamFormatPreference.remember(liveFormat, providerId: providerId)
        }
        enqueueBreakerEvent(
            .success,
            providerId: providerId,
            owner: owner,
            resolutionID: nil
        )
    }

    func handleStreamOpenFailure(
        channelId: String,
        owner: IPTVPlaybackLease.Owner?,
        message: String
    ) {
        guard let owner, isCurrentOwner(owner) else { return }
        let providerId = channel(id: channelId)?.providerId ?? lease.providerId
        if let signal = IPTVStreamBanSignal.classify(message: message) {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("Too many requests. Try again shortly."),
                technical: message
            )
            if let providerId {
                enqueueBreakerEvent(
                    .failure(
                        statusCode: signal.statusCode,
                        retryAfter: signal.retryAfter,
                        forceOpen: signal.isMaxConnections || signal.statusCode != nil
                    ),
                    providerId: providerId,
                    owner: owner,
                    resolutionID: nil
                )
            }
        } else {
            lastPlayError = IPTVPlayFailureDisplay.compose(
                friendly: L("This channel didn't play."),
                technical: message
            )
        }
        endPlayback(owner: owner)
        endZapTrace()
        ZapPhaseModel.shared.set(.idle)
    }

    func retryAfterMaxConnectionsIfNeeded(
        channelId: String,
        owner: IPTVPlaybackLease.Owner?,
        message: String
    ) async -> IPTVPlaybackAcquisition? {
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return nil }
        guard IPTVStreamBanSignal.classify(message: message)?.isMaxConnections == true else { return nil }
        guard IPTVMaxConnectionRetry.allowsAnotherAttempt(previousAttempts: maxConnectionRecoveries) else {
            return nil
        }
        let providerId = channel(id: channelId)?.providerId ?? lease.providerId ?? ""
        guard !providerId.isEmpty, providerId == lease.providerId else { return nil }
        maxConnectionRecoveries += 1
        let releasedAt = Date()
        releasePlayback(owner: owner)
        let wait = IPTVMaxConnectionRetry.remainingWait(
            elapsedSinceRelease: Date().timeIntervalSince(releasedAt)
        )
        if wait > 0 {
            guard isLatestPlaybackOwner(owner) else { return nil }
            isChangingChannel = true
            ZapPhaseModel.shared.set(.releasing(secondsLeft: Int(ceil(wait))))
            AppLog.info("iptv", "zap max-connections-retry wait=\(Int(wait * 1000))ms")
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled || !isLatestPlaybackOwner(owner) {
                if isLatestPlaybackOwner(owner) {
                    isChangingChannel = false
                    ZapPhaseModel.shared.set(.idle)
                }
                return nil
            }
        }
        guard isLatestPlaybackOwner(owner), !Task.isCancelled else {
            if isLatestPlaybackOwner(owner) {
                isChangingChannel = false
                ZapPhaseModel.shared.set(.idle)
            }
            return nil
        }
        let newOwner = makePlaybackOwner()
        let opened = await beginPlayback(
            trigger: .confirmedSelection,
            owner: newOwner,
            providerId: providerId
        )
        if opened, isCurrentOwner(newOwner), !Task.isCancelled {
            ZapPhaseModel.shared.set(.connecting)
            return IPTVPlaybackAcquisition(owner: newOwner, providerId: providerId)
        }
        if opened { endPlayback(owner: newOwner) }
        if isLatestPlaybackOwner(newOwner) {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
        return nil
    }

    func shouldProbeTS(channelId: String, owner: IPTVPlaybackLease.Owner?) -> Bool {
        _ = channelId
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return false }
        return liveAllowsHLSFallback && liveFormat == .ts && !liveDidFallback
    }

    func hlsFallbackURL(
        channelId: String,
        owner: IPTVPlaybackLease.Owner?,
        failureMessage: String?
    ) async -> URL? {
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return nil }
        let ban = failureMessage.flatMap { IPTVStreamBanSignal.classify(message: $0) } != nil
        let preference: IPTVFormatFallback.Preference = liveAllowsHLSFallback ? .auto : (liveFormat == .hls ? .hls : .ts)
        let step = IPTVFormatFallback.decide(
            preference: preference,
            remembered: liveFormat == .hls ? .hls : .ts,
            attempt: liveDidFallback ? 2 : 1,
            failureIsBan: ban
        )
        guard case .retryHLS = step else { return nil }
        guard !liveDidFallback, !liveFallbackClaimed else { return nil }
        guard let channel = channel(id: channelId) else { return nil }
        let providerId = channel.providerId.isEmpty ? (lease.providerId ?? "") : channel.providerId
        guard !providerId.isEmpty, providerId == lease.providerId, let service = services[providerId] else {
            return nil
        }
        let kind = providerKinds[providerId] ?? IPTVProviderStore.provider(id: providerId)?.credentials.kind
        guard kind == .xtream else { return nil }
        liveFallbackClaimed = true
        do {
            let url = try await service.playbackURL(for: channel, format: .hls)
            guard isCurrentOwner(owner), lease.holdsSlot else { return nil }
            if Task.isCancelled {
                liveFallbackClaimed = false
                return nil
            }
            logZap("url", fields: "host=\(url.host ?? "?") format=hls fallback=1")
            return url
        } catch {
            if isCurrentOwner(owner) { liveFallbackClaimed = false }
            AppLog.warn("iptv", "hls fallback URL failed: \(error.localizedDescription)")
            return nil
        }
    }

    func commitLiveFormatHLS(owner: IPTVPlaybackLease.Owner?) -> Bool {
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return false }
        liveDidFallback = true
        liveFormat = .hls
        return true
    }

    func releaseLiveFormatClaim(owner: IPTVPlaybackLease.Owner?) {
        guard let owner, isCurrentOwner(owner) else { return }
        if !liveDidFallback { liveFallbackClaimed = false }
    }

    var liveReconnectPreference: LiveReconnectPolicy.Format {
        switch IPTVStreamFormatPreference.current {
        case .auto: return .auto
        case .ts: return .ts
        case .hls: return .hls
        }
    }

    func isStreamBanSignal(_ message: String) -> Bool {
        IPTVStreamBanSignal.classify(message: message) != nil
    }

    func reconnectPlaybackURL(
        channelId: String,
        owner: IPTVPlaybackLease.Owner?,
        format: LiveReconnectPolicy.Format
    ) async -> URL? {
        guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return nil }
        guard let channel = channel(id: channelId) else { return nil }
        let providerId = channel.providerId.isEmpty ? (lease.providerId ?? "") : channel.providerId
        guard !providerId.isEmpty, providerId == lease.providerId, let service = services[providerId] else {
            return nil
        }
        let concrete: IPTVStreamFormat = (format == .hls) ? .hls : .ts
        do {
            let url = try await service.playbackURL(for: channel, format: concrete)
            guard isCurrentOwner(owner), lease.holdsSlot, !Task.isCancelled else { return nil }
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
