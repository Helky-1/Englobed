import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - EPG

extension IPTVStore {
    func refreshEPG(force: Bool = false, foregroundResume: Bool = false) async {
        guard !services.isEmpty else { return }
        let preferGlobal = epgPreferChannelIds()
        guard !preferGlobal.isEmpty || force else { return }
        if force { resetXMLTVGuideBootstrap() }

        await withTaskGroup(of: (String, IPTVCatalogSnapshot?).self) { group in
            for (providerId, service) in services {
                let localPrefer = preferGlobal.compactMap { gid -> String? in
                    guard let ch = channelsById[gid], ch.providerId == providerId else { return nil }
                    return ch.apiStreamId
                }
                group.addTask {
                    let updated = await service.refreshEPGIfNeeded(
                        force: force,
                        foregroundResume: foregroundResume,
                        preferChannelIds: localPrefer
                    )
                    return (providerId, updated)
                }
            }
            let annotate = IPTVProviderStore.enabledProviders.count > 1
            var didChange = false
            for await (providerId, updated) in group {
                guard let updated else { continue }
                let name = IPTVProviderStore.provider(id: providerId)?.name ?? providerId
                let namespaced = updated.namespaced(
                    forProvider: providerId,
                    displayName: name,
                    annotateCategories: annotate
                )
                if mergeEPG(namespaced.epgByChannel, prefer: preferGlobal) {
                    didChange = true
                }
            }
            if didChange {
                IPTVEPGSignal.shared.bump()
            }
        }
        await syncXMLTVRetryMirror()
    }

    /// Logos des chaînes (URL déjà normalisées au parse) — pour prefetch viewport.
    func logoURLs(for channelIds: [String]) -> [URL] {
        channelIds.compactMap { channelsById[$0]?.logoURL }
    }

    /// `true` si chaque id a au moins `minProgrammes` entrées EPG (liste→guide : 2 → 16).
    func hasEPGCoverage(for channelIds: [String], minProgrammes: Int) -> Bool {
        let need = max(1, minProgrammes)
        guard !channelIds.isEmpty else { return true }
        return channelIds.allSatisfy { (epgByChannel[$0]?.count ?? 0) >= need }
    }

    /// Ids du viewport encore sous-couverts (vide ou trop peu de programmes pour la limite demandée).
    func missingEPGIds(in channelIds: [String], minProgrammes: Int) -> [String] {
        let need = max(1, minProgrammes)
        return channelIds.filter { (epgByChannel[$0]?.count ?? 0) < need }
    }

    /// Minutes restantes du backoff XMLTV (max parmi les fournisseurs). `nil` si aucun.
    /// Lit le miroir MainActor (rafraîchi après `refreshEPG` / `prefetchEPG`).
    func xmltvRetryMinutesRemaining(now: Date = Date()) -> Int? {
        guard let notBefore = xmltvRetryNotBefore else { return nil }
        let seconds = notBefore.timeIntervalSince(now)
        guard seconds > 0 else { return nil }
        return Int((seconds / 60).rounded(.up))
    }

    func syncXMLTVRetryMirror() async {
        var deadlines: [Date] = []
        for service in services.values {
            if let deadline = await service.xmltvRetryNotBefore() {
                deadlines.append(deadline)
            }
        }
        xmltvRetryNotBefore = deadlines.max()
        xmltvGuideBootstrapDone = true
    }

    /// Nouveau cycle EPG (force / providers) — réaffiche le chargement jusqu’au prochain sync.
    func resetXMLTVGuideBootstrap() {
        xmltvGuideBootstrapDone = false
    }

    /// État guide pour une rangée (pure via `EPGRowState.decide`) — pas de fetch.
    func epgRowState(
        for channelId: String,
        minProgrammes: Int = 1,
        isPrefetching: Bool,
        now: Date = Date()
    ) -> EPGRowState {
        let hasProgrammes = (epgByChannel[channelId]?.count ?? 0) >= max(1, minProgrammes)
        return EPGRowState.decide(
            hasProgrammes: hasProgrammes,
            isPrefetching: isPrefetching && !hasProgrammes,
            downloadFailedRetryMinutes: xmltvRetryMinutesRemaining(now: now),
            guideBootstrapPending: !xmltvGuideBootstrapDone && !hasProgrammes
        )
    }

    /// EPG à la demande pour un sous-ensemble (viewport / récents). `limit` borné par `maxProgrammesPerChannel`.
    /// Skip si le viewport a déjà assez de programmes ; ne bump `catalogRevision` que si le cache change.
    func prefetchEPG(for channelIds: [String], limit: Int = 2) async {
        let programmeLimit = min(max(limit, 1), IPTVCatalogService.maxProgrammesPerChannel)
        let prefer = Array(
            (channelIds + RecentChannels.ids).uniqued().prefix(IPTVCatalogService.maxCachedEPGChannels)
        )
        let viewportMissing = missingEPGIds(in: channelIds, minProgrammes: programmeLimit)
        guard !viewportMissing.isEmpty else { return }

        let channelIdSet = Set(channelIds)
        let recentSet = Set(RecentChannels.ids)
        let viewportMissingSet = Set(viewportMissing)
        let missingPrefer = prefer.filter { id in
            (channelIdSet.contains(id) || recentSet.contains(id))
                && (epgByChannel[id]?.count ?? 0) < programmeLimit
        }
        let missingPreferSet = Set(missingPrefer)

        var byProvider: [String: [String]] = [:]
        for id in prefer {
            guard let channel = channelsById[id] else { continue }
            if missingPreferSet.contains(id) || viewportMissingSet.contains(id) {
                byProvider[channel.providerId, default: []].append(id)
            }
        }
        guard !byProvider.isEmpty else { return }

        var didChange = false
        let batches = Self.epgProviderBatches(Array(byProvider), cap: PerformanceRuntime.profile.epgPrefetchConcurrency)
        for batch in batches {
            await withTaskGroup(of: [String: [IPTVEPGEntry]].self) { group in
                for (providerId, globalIds) in batch {
                    guard let service = services[providerId] else { continue }
                    let pairs: [(local: String, global: String)] = globalIds.compactMap { gid in
                        guard let ch = channelsById[gid] else { return nil }
                        return (ch.apiStreamId, gid)
                    }
                    // Ordre du viewport conservé : le repli `get_short_epg` ne prend que les 12 premiers.
                    let localIds = pairs.map(\.local).uniqued()
                    let limitCapture = programmeLimit
                    group.addTask {
                        let map = await service.prefetchShortEPG(for: localIds, limit: limitCapture)
                        var remapped: [String: [IPTVEPGEntry]] = [:]
                        // Plusieurs globals peuvent partager le même stream_id API (doublons #2…).
                        for (localId, globalId) in pairs {
                            guard let list = map[localId], !list.isEmpty else { continue }
                            remapped[globalId] = list.map { entry in
                                IPTVEPGEntry(
                                    id: entry.id,
                                    channelId: globalId,
                                    title: entry.title,
                                    start: entry.start,
                                    end: entry.end,
                                    summary: entry.summary
                                )
                            }
                        }
                        return remapped
                    }
                }
                for await chunk in group {
                    if mergeEPG(chunk, prefer: prefer) {
                        didChange = true
                    }
                }
            }
        }
        if didChange {
            IPTVEPGSignal.shared.bump()
        }
        await syncXMLTVRetryMirror()
        await logEPGAbsenceDiagnostics(for: channelIds, minProgrammes: programmeLimit)
    }

    /// Causes d’absence EPG pour la tranche demandée (pas de secret / URL).
    func logEPGAbsenceDiagnostics(for channelIds: [String], minProgrammes: Int) async {
        let missing = missingEPGIds(in: channelIds, minProgrammes: minProgrammes)
            .filter { id in
                guard let name = channelsById[id]?.name else { return true }
                return !IPTVChannelNameNormalizer.isSeparatorChannelName(name)
            }
        guard !missing.isEmpty else { return }

        var indexNil = false
        var providersChecked = Set<String>()
        for id in missing {
            guard let providerId = channelsById[id]?.providerId,
                  providersChecked.insert(providerId).inserted,
                  let service = services[providerId] else { continue }
            if await !service.hasXMLTVIndex() {
                indexNil = true
            }
        }
        if indexNil {
            AppLog.info("iptv", "epg absent cause=index XMLTV nul")
        }
        if let minutes = xmltvRetryMinutesRemaining(), minutes > 0 {
            AppLog.info("iptv", "epg absent cause=backoff XMLTV en cours (\(minutes) min)")
        }
        let hasNoMatch = missing.contains { id in
            epgRowState(for: id, minProgrammes: minProgrammes, isPrefetching: false) == .unavailable(.noMatch)
        }
        if hasNoMatch {
            AppLog.info("iptv", "epg absent cause=aucun match")
        }
    }

    /// Réserve un créneau anti-ban. Si le plafond est tenu par la **grâce** post-`close`,
    /// attend (sommeils bornés, annulables) jusqu’à `barrierWaitLimit` plutôt que d’échouer.
    ///
    /// Invariants (`IPTVPlaybackLease`) : `beginPlayback` et `endPlayback(owner:)` sont appariés.
    /// `holdsSlot` n’est vrai qu’après un `open` réussi, jusqu’au `endPlayback(owner:)` qui `close`.
    /// Un second `beginPlayback` pour le **même owner et provider** pendant que le créneau est tenu
    /// retourne `true` sans second `open` (repli HLS, retry sur le flux courant).
    func epgEntries(for channelId: String) -> [IPTVEPGEntry] {
        epgByChannel[channelId] ?? []
    }

    func epgPreferChannelIds() -> [String] {
        let group = Preferences.string(.liveGroup)
        // Prefixe borné sans recopier toute la catégorie « All » (orderedIds déjà en store).
        let visible: ArraySlice<String>
        if group == nil || group == IPTVCatalogService.allCategoryId {
            visible = orderedIds.prefix(80)
        } else if group == IPTVCatalogService.recentCategoryId {
            visible = RecentChannels.ids.prefix(80)
        } else if let group {
            visible = (channelsByCategoryId[group] ?? []).prefix(80)
        } else {
            visible = orderedIds.prefix(80)
        }
        return Array((RecentChannels.ids + visible).uniqued().prefix(IPTVCatalogService.maxCachedEPGChannels))
    }
    func mergeEPG(_ map: [String: [IPTVEPGEntry]], prefer: [String]) -> Bool {
        guard !map.isEmpty else { return false }
        var changed = false
        for (id, list) in map where !list.isEmpty {
            if epgByChannel[id] != list {
                epgByChannel[id] = list
                changed = true
            }
        }
        let beforeCount = epgByChannel.count
        let beforeKeys = epgByChannel.keys
        epgByChannel = IPTVCatalogService.boundedEPG(
            epgByChannel,
            prefer: prefer,
            limit: IPTVCatalogService.maxProgrammesPerChannel,
            retainOthers: true
        )
        if epgByChannel.count != beforeCount || Set(epgByChannel.keys) != Set(beforeKeys) {
            changed = true
        }
        if changed {
            epgSliceDirty = true
            saveEPGSliceIfNeeded(force: false)
        }
        return changed
    }

    /// Restaure la tranche EPG disque si empreinte providers + TTL OK (après catalogue).
    func hydrateEPGSliceFromDisk() {
        let fingerprint = providersFingerprint()
        guard fingerprint != lastHydratedSliceFingerprint || epgByChannel.isEmpty else { return }
        guard let loaded = epgSliceCache.loadIfFresh(expectedFingerprint: fingerprint) else {
            return
        }
        var kept: [String: [IPTVEPGEntry]] = [:]
        kept.reserveCapacity(min(loaded.count, IPTVCatalogService.maxCachedEPGChannels))
        for (id, list) in loaded {
            guard channelsById[id] != nil, !list.isEmpty else { continue }
            kept[id] = list
        }
        guard !kept.isEmpty else { return }
        let prefer = epgPreferChannelIds()
        let merged = IPTVCatalogService.boundedEPG(
            epgByChannel.merging(kept) { current, disk in current.isEmpty ? disk : current },
            prefer: prefer,
            limit: IPTVCatalogService.maxProgrammesPerChannel,
            retainOthers: true
        )
        if merged != epgByChannel {
            epgByChannel = merged
            IPTVEPGSignal.shared.bump()
        }
        lastHydratedSliceFingerprint = fingerprint
        epgSliceDirty = false
    }

    /// Flush synchrone (background) — ignore le throttle si dirty.
    func flushEPGSliceToDisk() {
        saveEPGSliceIfNeeded(force: true)
    }

    func saveEPGSliceIfNeeded(force: Bool) {
        guard epgSliceDirty || force else { return }
        guard !epgByChannel.isEmpty else { return }
        if !force, let last = lastEPGSliceSave,
           Date().timeIntervalSince(last) < Self.epgSliceSaveMinInterval {
            return
        }
        // `force` depuis background : sauver même si dirty vient d’être consommé par un save récent.
        if force, !epgSliceDirty, let last = lastEPGSliceSave,
           Date().timeIntervalSince(last) < 2 {
            return
        }
        let fingerprint = providersFingerprint()
        let snapshot = epgByChannel
        let cache = epgSliceCache
        lastEPGSliceSave = Date()
        epgSliceDirty = false
        lastHydratedSliceFingerprint = fingerprint
        if force {
            cache.save(snapshot, fingerprint: fingerprint)
        } else {
            Task.detached(priority: .utility) {
                cache.save(snapshot, fingerprint: fingerprint)
            }
        }
    }
}

