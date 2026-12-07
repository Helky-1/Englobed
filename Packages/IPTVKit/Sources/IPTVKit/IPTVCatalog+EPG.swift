import Foundation

extension IPTVCatalogService {
    public func refreshEPGIfNeeded(
        force: Bool = false,
        foregroundResume: Bool = false,
        preferChannelIds: [String] = []
    ) async -> IPTVCatalogSnapshot? {
        guard var snapshot = cached else { return nil }
        let prefer = Array(preferChannelIds.prefix(Self.maxCachedEPGChannels))
        guard !prefer.isEmpty || force else { return snapshot }
        guard epgPolicy.shouldRefresh(force: force, foregroundResume: foregroundResume) else {
            return snapshot
        }
        if force {
            clearEPGMemoryAndDisk()
        }
        let epg = await fetchEPG(for: snapshot, prefer: prefer, force: force)
        var merged = snapshot.epgByChannel
        for (id, list) in epg where !list.isEmpty {
            merged[id] = list
        }
        snapshot.epgByChannel = Self.boundedEPG(
            merged,
            prefer: prefer,
            limit: Self.maxProgrammesPerChannel,
            retainOthers: true
        )
        cached = snapshot
        return snapshot
    }

    public func shortEPG(streamId: String, limit: Int = 4) async throws -> [IPTVEPGEntry] {
        if let cachedList = cached?.epgByChannel[streamId], !cachedList.isEmpty {
            return Array(cachedList.prefix(limit))
        }
        if credentials.kind == .m3u {
            return []
        }
        guard let xtream else { throw IPTVError.incompleteCredentials }
        return try await withEPGNetworkSlot {
            _ = try await xtream.authenticate()
            return try await xtream.shortEPG(streamId: streamId, limit: limit)
        }
    }

    /// EPG à la demande pour les ids visibles (+ appelant ajoute les récents).
    /// Xtream / M3U : XMLTV téléchargé 1× / TTL, jointure locale sur le sous-ensemble demandé
    /// (changement de catégorie ≠ re-téléchargement). Une chaîne vue en liste (peu de programmes)
    /// est ré-extraite jusqu’à `limit`. Xtream : si l’index XMLTV n’est pas prêt, repli
    /// `get_short_epg` (12 max) en parallèle du chargement ; sinon, seulement les ids absents de l’index.
    public func prefetchShortEPG(for channelIds: [String], limit: Int = 2) async -> [String: [IPTVEPGEntry]] {
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        let ids = Array(channelIds.prefix(Self.maxCachedEPGChannels))
        guard !ids.isEmpty else { return [:] }

        if credentials.kind == .xtream, let pendingJoin = inflightXMLTVJoin {
            _ = await pendingJoin.value
        }
        if credentials.kind == .xtream, xmltvIndexPending() {
            return await prefetchXtreamShortEPGWhileXMLTVLoads(ids: ids, capped: capped)
        }

        let underCovered = ids.filter { (cached?.epgByChannel[$0]?.count ?? 0) < capped }
        if !underCovered.isEmpty {
            let fetched = await joinXMLTV(preferring: underCovered, limit: capped)
            applyEPGSlice(fetched, prefer: ids)
        }

        if credentials.kind == .m3u {
            return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
                guard let list = cached?.epgByChannel[id], !list.isEmpty else { return nil }
                return (id, Array(list.prefix(capped)))
            }, uniquingKeysWith: { first, _ in first })
        }

        var result: [String: [IPTVEPGEntry]] = [:]
        var covered: Set<String> = []
        covered.reserveCapacity(ids.count)
        for id in ids {
            if let list = cached?.epgByChannel[id], !list.isEmpty {
                result[id] = Array(list.prefix(capped))
                covered.insert(id)
            } else if !isAbsentFromXMLTVIndex(id) {
                covered.insert(id)
            }
        }

        let circuitOpen = !(await breaker.allowRequest())
        let fallbackIds = IPTVShortEPGFallback.channelIds(
            kind: .xtream,
            orderedIds: ids,
            coveredIds: covered,
            circuitOpen: circuitOpen
        )
        if !Task.isCancelled {
            let fallback = await fetchShortEPGFallback(
                fallbackIds,
                limit: capped,
                gate: nil,
                indexEpoch: nil
            )
            logShortEPGFallbackUsage(fallback)
            for (id, list) in fallback where !list.isEmpty {
                result[id] = list
            }
        }
        applyEPGSlice(result, prefer: ids)
        return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
            guard let list = result[id] ?? cached?.epgByChannel[id], !list.isEmpty else { return nil }
            return (id, Array(list.prefix(capped)))
        }, uniquingKeysWith: { first, _ in first })
    }

    /// Index absent ou TTL dépassé : le repli ne doit pas attendre le téléchargement XMLTV.
    func xmltvIndexPending(now: Date = Date()) -> Bool {
        if xmltvByEPGId == nil { return true }
        return epgPolicy.shouldRefresh(now: now, force: false, foregroundResume: false)
    }

    /// Xtream seulement. `get_short_epg` des sous-couvertes (12 max) pendant `joinXMLTV`.
    /// L’index, une fois commis, complète ou remplace le repli — pas une seconde requête sur un id couvert.
    func prefetchXtreamShortEPGWhileXMLTVLoads(
        ids: [String],
        capped: Int
    ) async -> [String: [IPTVEPGEntry]] {
        var covered: Set<String> = []
        var underCovered: [String] = []
        covered.reserveCapacity(ids.count)
        underCovered.reserveCapacity(ids.count)
        for id in ids {
            if (cached?.epgByChannel[id]?.count ?? 0) >= capped {
                covered.insert(id)
            } else {
                underCovered.append(id)
            }
        }
        guard !underCovered.isEmpty, !Task.isCancelled else {
            return mergedEPGSlice(ids: ids, capped: capped, overlay: [:])
        }

        // Posé avant tout `await` : un second prefetch attend cette jointure, sans second repli.
        let epoch = xmltvIndexEpoch
        let gate = IPTVXMLTVSliceGate()
        let joinTask = Task { () -> [String: [IPTVEPGEntry]] in
            let slice = await self.publishXMLTVJoin(preferring: underCovered, limit: capped, gate: gate)
            await self.finishXMLTVJoin(slice, prefer: ids)
            return slice
        }
        inflightXMLTVJoin = joinTask

        let circuitOpen = !(await breaker.allowRequest())
        if Task.isCancelled {
            joinTask.cancel()
            _ = await joinTask.value
            return mergedEPGSlice(ids: ids, capped: capped, overlay: [:])
        }
        let fallbackIds = IPTVShortEPGFallback.channelIds(
            kind: .xtream,
            orderedIds: ids,
            coveredIds: covered,
            circuitOpen: circuitOpen
        )
        let fallback = await fetchShortEPGFallback(
            fallbackIds,
            limit: capped,
            gate: gate,
            indexEpoch: epoch
        )
        logShortEPGFallbackUsage(fallback)
        if Task.isCancelled {
            joinTask.cancel()
        }
        let snap = await gate.coverage()
        // Index déjà là, repli vide, ou annulation : un seul résultat fusionné (XMLTV remplace).
        if Task.isCancelled || snap.ready || fallback.isEmpty {
            let xmltv = await joinTask.value
            var merged = fallback
            for (id, list) in xmltv where !list.isEmpty {
                merged[id] = list
            }
            applyEPGSlice(merged, prefer: ids)
            return mergedEPGSlice(ids: ids, capped: capped, overlay: merged)
        }
        // Repli prêt pendant que le XMLTV charge encore : le store peut peindre tout de suite.
        // `finishXMLTVJoin` écrit ensuite le guide s’il est au moins aussi riche.
        applyEPGSliceIfRicher(fallback, prefer: ids, replaceOnTie: false)
        return mergedEPGSlice(ids: ids, capped: capped, overlay: fallback)
    }

    /// Pose la jointure sans écraser un guide déjà plus long. Libère l’attente des prefetch suivants.
    func finishXMLTVJoin(_ slice: [String: [IPTVEPGEntry]], prefer: [String]) {
        inflightXMLTVJoin = nil
        applyEPGSliceIfRicher(slice, prefer: prefer, replaceOnTie: true)
    }

    /// `replaceOnTie` : le XMLTV remplace le repli de même longueur ; le repli ne remplace pas un XMLTV déjà posé.
    func applyEPGSliceIfRicher(
        _ slice: [String: [IPTVEPGEntry]],
        prefer: [String],
        replaceOnTie: Bool
    ) {
        guard !slice.isEmpty else { return }
        var richer: [String: [IPTVEPGEntry]] = [:]
        richer.reserveCapacity(slice.count)
        for (id, list) in slice where !list.isEmpty {
            let have = cached?.epgByChannel[id]?.count ?? 0
            if list.count > have || (replaceOnTie && list.count == have) {
                richer[id] = list
            }
        }
        applyEPGSlice(richer, prefer: prefer)
    }

    func publishXMLTVJoin(
        preferring prefer: [String],
        limit: Int,
        gate: IPTVXMLTVSliceGate
    ) async -> [String: [IPTVEPGEntry]] {
        if Task.isCancelled {
            await gate.publish([:])
            return [:]
        }
        let slice = await joinXMLTV(preferring: prefer, limit: limit)
        await gate.publish(slice)
        return slice
    }

    func logShortEPGFallbackUsage(_ fallback: [String: [IPTVEPGEntry]]) {
        let count = fallback.values.reduce(0) { partial, list in
            partial + (list.isEmpty ? 0 : 1)
        }
        guard count > 0 else { return }
        AppLog.info("iptv", "epg absent cause=repli Xtream utilisé (\(count) chaînes)")
    }

    /// Repli séquentiel (gate `shortEPG` = 1). S’arrête si la tâche est annulée ou si le coupe-circuit s’ouvre.
    /// Si la jointure XMLTV se termine entre deux ids, les ids qu’elle couvre ne sont pas redemandés.
    func fetchShortEPGFallback(
        _ ids: [String],
        limit: Int,
        gate: IPTVXMLTVSliceGate?,
        indexEpoch: UInt64?
    ) async -> [String: [IPTVEPGEntry]] {
        guard !ids.isEmpty else { return [:] }
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        var result: [String: [IPTVEPGEntry]] = [:]
        for id in ids {
            if Task.isCancelled { break }
            if !(await breaker.allowRequest()) { break }
            if (cached?.epgByChannel[id]?.count ?? 0) >= capped { continue }
            if let gate {
                let snap = await gate.coverage()
                if snap.ready {
                    if snap.ids.contains(id) || !isAbsentFromXMLTVIndex(id) { continue }
                } else if let indexEpoch, xmltvIndexEpoch != indexEpoch, !isAbsentFromXMLTVIndex(id) {
                    continue
                }
            }
            do {
                let list = try await shortEPGPerChannel(streamId: id, limit: capped)
                if !list.isEmpty { result[id] = list }
                if Task.isCancelled { break }
            } catch is CancellationError {
                break
            } catch {
                if Task.isCancelled { break }
            }
        }
        return result
    }

    func mergedEPGSlice(
        ids: [String],
        capped: Int,
        overlay: [String: [IPTVEPGEntry]]
    ) -> [String: [IPTVEPGEntry]] {
        Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
            let over = overlay[id]
            let stored = cached?.epgByChannel[id]
            let list: [IPTVEPGEntry]?
            switch (over, stored) {
            case let (o?, s?) where s.count >= o.count:
                list = s
            case let (o?, _):
                list = o
            case let (nil, s?):
                list = s
            default:
                list = nil
            }
            guard let list, !list.isEmpty else { return nil }
            return (id, Array(list.prefix(capped)))
        }, uniquingKeysWith: { first, _ in first })
    }

    /// `get_short_epg` direct (sans lire le cache) — repli ciblé.
    func shortEPGPerChannel(streamId: String, limit: Int) async throws -> [IPTVEPGEntry] {
        guard let xtream else { throw IPTVError.incompleteCredentials }
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        return try await withEPGNetworkSlot {
            try Task.checkCancellation()
            _ = try await xtream.authenticate()
            try Task.checkCancellation()
            return try await xtream.shortEPG(streamId: streamId, limit: capped)
        }
    }

    /// Now/next uniquement. N’attend pas `epgGate` (XMLTV peut le tenir pendant tout le téléchargement).
    /// Rate-limit hôte : déjà appliqué par `XtreamClient`. Timeout HTTP : `XtreamClient.shortEPGTimeout`.
    func withEPGNetworkSlot<T: Sendable>(
        _ body: () async throws -> T
    ) async rethrows -> T {
        await shortEPGGate.acquire()
        do {
            let value = try await body()
            await shortEPGGate.release()
            return value
        } catch {
            await shortEPGGate.release()
            throw error
        }
    }

    func applyEPGSlice(_ slice: [String: [IPTVEPGEntry]], prefer: [String]) {
        guard !slice.isEmpty, var snapshot = cached else { return }
        for (id, list) in slice where !list.isEmpty {
            snapshot.epgByChannel[id] = list
        }
        snapshot.epgByChannel = Self.boundedEPG(
            snapshot.epgByChannel,
            prefer: prefer,
            limit: Self.maxProgrammesPerChannel,
            retainOthers: true
        )
        cached = snapshot
    }

    static func pruneUpcoming(
        _ map: [String: [IPTVEPGEntry]],
        limit: Int,
        now: Date = Date()
    ) -> [String: [IPTVEPGEntry]] {
        var out: [String: [IPTVEPGEntry]] = [:]
        for (id, list) in map {
            let upcoming = list.filter { $0.end > now }.sorted { $0.start < $1.start }
            let trimmed = Array(upcoming.prefix(limit))
            if !trimmed.isEmpty {
                out[id] = trimmed
            }
        }
        return out
    }

    public static func boundedEPG(
        _ map: [String: [IPTVEPGEntry]],
        prefer preferIds: [String],
        limit: Int,
        now: Date = Date(),
        retainOthers: Bool = true
    ) -> [String: [IPTVEPGEntry]] {
        let pruned = pruneUpcoming(map, limit: limit, now: now)
        var result: [String: [IPTVEPGEntry]] = [:]
        result.reserveCapacity(min(maxCachedEPGChannels, pruned.count))
        for id in preferIds {
            guard result.count < maxCachedEPGChannels else { break }
            if let list = pruned[id], !list.isEmpty {
                result[id] = list
            }
        }
        guard retainOthers || preferIds.isEmpty else { return result }

        var rest = pruned.keys.filter { result[$0] == nil }
        let airing = rest.filter { id in pruned[id]?.contains(where: { $0.isAiring(at: now) }) == true }
        let airingSet = Set(airing)
        rest = airing + rest.filter { !airingSet.contains($0) }
        for id in rest {
            guard result.count < maxCachedEPGChannels else { break }
            if let list = pruned[id], !list.isEmpty {
                result[id] = list
            }
        }
        return result
    }
}
