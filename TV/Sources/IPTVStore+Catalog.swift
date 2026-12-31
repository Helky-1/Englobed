import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - Catalog / zap workspace

extension IPTVStore {
    func channel(id: String) -> IPTVChannel? {
        channelsById[id]
    }

    /// Chaînes déjà indexées pour ce fournisseur (O(1), pas d’appel réseau).
    func channelCount(for providerId: String) -> Int {
        idsByProvider[providerId]?.count ?? 0
    }

    /// `true` si le coupe-circuit lecture bloque encore. Lecture locale, pas de réseau.
    /// Signature `async` conservée pour limiter le périmètre de migration des appelants.
    func playbackBreakerIsOpen(providerId: String) async -> Bool {
        playbackCircuitBreaker(for: providerId).allowRequest() == false
    }

    /// Découpe les fournisseurs. `cap >= count` (ou `Int.max`) = un seul lot, comme avant.
    static func epgProviderBatches(
        _ providers: [(key: String, value: [String])],
        cap: Int
    ) -> [[(key: String, value: [String])]] {
        guard !providers.isEmpty else { return [] }
        if cap >= providers.count { return [providers] }
        let size = max(1, cap)
        var batches: [[(key: String, value: [String])]] = []
        var index = 0
        while index < providers.count {
            let end = min(index + size, providers.count)
            batches.append(Array(providers[index..<end]))
            index = end
        }
        return batches
    }

    /// Infos compte Xtream (après load) — `nil` si M3U / pas encore chargé.
    func accountStatus(for providerId: String) -> IPTVAccountStatus? {
        accountStatusByProvider[providerId]
    }

    /// Plafond connexions connu (Xtream ou barrière).
    func maxConnections(for providerId: String) -> Int? {
        if let status = accountStatusByProvider[providerId] {
            return status.maxConnections
        }
        return maxConnectionsByProvider[providerId]
    }

    /// Badge multi-source : nom provider si ≥2 enabled, sinon `nil`.
    func providerBadge(for channelId: String) -> String? {
        guard IPTVProviderStore.enabledProviders.count > 1,
              let providerId = channelsById[channelId]?.providerId,
              !providerId.isEmpty else { return nil }
        return IPTVProviderStore.provider(id: providerId)?.name
    }

    /// Recherche locale bornée (nom) — scan linéaire early-exit, jamais de republish catalogue.
    /// EPG now uniquement si déjà en cache (pas de fetch).
    func searchChannels(matching query: String, limit: Int = 40) -> [MediaItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard needle.count >= 2, !channelsById.isEmpty else { return [] }
        let cap = max(1, min(limit, Self.maxZapWorkingSet))
        var out: [MediaItem] = []
        out.reserveCapacity(min(cap, 40))
        for id in orderedIds {
            guard let channel = channelsById[id] else { continue }
            guard channel.name.localizedCaseInsensitiveContains(needle) else { continue }
            out.append(channel.asMediaItem(now: nowAndNext(for: id).now))
            if out.count >= cap { break }
        }
        return out
    }

    func nowAndNext(for channelId: String, at date: Date = Date()) -> (now: IPTVEPGEntry?, next: IPTVEPGEntry?) {
        let list = epgByChannel[channelId] ?? []
        let now = list.first { $0.isAiring(at: date) }
        let next = list.first { entry in
            guard entry.id != now?.id else { return false }
            return entry.start >= (now?.end ?? date)
        }
        return (now, next)
    }

    /// Ids uniquement — pas de copie d’objets chaîne.
    func orderedChannelIds(categoryId: String?) -> [String] {
        if categoryId == IPTVCatalogService.recentCategoryId {
            return RecentChannels.ids.filter { channelsById[$0] != nil }
        }
        if categoryId == nil || categoryId == IPTVCatalogService.allCategoryId {
            return orderedIds
        }
        return channelsByCategoryId[categoryId!] ?? []
    }

    func orderedChannels(categoryId: String?) -> [IPTVChannel] {
        orderedChannelIds(categoryId: categoryId).compactMap { channelsById[$0] }
    }

    /// Nombre de chaînes d’une catégorie — SQL si 1 provider, sinon compte mémoire.
    func channelCount(categoryId: String?) async -> Int {
        if categoryId == IPTVCatalogService.recentCategoryId {
            return RecentChannels.ids.filter { channelsById[$0] != nil }.count
        }
        let memoryCount = memoryChannelCount(categoryId: categoryId)
        let providers = IPTVProviderStore.enabledProviders
        if providers.count == 1,
           let provider = providers.first,
           let service = services[provider.id] {
            let sqlCategory = IPTVNamespacedID.localCategory(categoryId, providerId: provider.id)
            do {
                let indexed = try await service.indexedChannelCount(categoryId: sqlCategory)
                // Index SQLite = snapshot local ; si 0 alors que la mémoire a des chaînes → repli.
                if indexed > 0 || memoryCount == 0 {
                    return indexed
                }
            } catch {
                // Repli mémoire.
            }
        }
        return memoryCount
    }

    /// Index absolu dans la catégorie.
    /// All / cache / SQL (1 provider async via `channelAbsoluteIndexAsync`) — sync O(1) mémoire.
    func channelAbsoluteIndex(_ id: String, categoryId: String?) -> Int? {
        if categoryId == IPTVCatalogService.recentCategoryId {
            return RecentChannels.ids.firstIndex(of: id)
        }
        if categoryId == nil || categoryId == IPTVCatalogService.allCategoryId {
            return orderedIndexById[id]
        }
        let cat = categoryId!
        if let cached = absoluteIndexCache, cached.categoryId == cat {
            return cached.map[id]
        }
        let ids = channelsByCategoryId[cat] ?? []
        var map = [String: Int](minimumCapacity: ids.count)
        for (index, channelId) in ids.enumerated() {
            map[channelId] = index
        }
        absoluteIndexCache = (cat, map)
        return map[id]
    }

    /// Index absolu : tente SQLite (1 provider) puis repli synchrone O(1).
    func channelAbsoluteIndexAsync(_ id: String, categoryId: String?) async -> Int? {
        if categoryId == IPTVCatalogService.recentCategoryId {
            return channelAbsoluteIndex(id, categoryId: categoryId)
        }
        let providers = IPTVProviderStore.enabledProviders
        if providers.count == 1,
           let provider = providers.first,
           let service = services[provider.id] {
            let sqlCategory = IPTVNamespacedID.localCategory(categoryId, providerId: provider.id)
            let localId = IPTVNamespacedID.local(id, providerId: provider.id)
            do {
                if let index = try await service.indexedAbsoluteIndex(
                    id: localId,
                    categoryId: sqlCategory
                ) {
                    return index
                }
            } catch {
                // Repli mémoire.
            }
        }
        return channelAbsoluteIndex(id, categoryId: categoryId)
    }

    /// Page d’ids pour la fenêtre UI : SQLite d’abord (**1 provider**), mémoire en repli.
    /// Multi-provider → toujours mémoire fusionnée (pas de merge SQL cross-providers).
    /// Les ids renvoyés sont **namespacés** (`providerId:local`) pour coller à `channelsById`.
    func pagedChannelIds(
        categoryId: String?,
        offset: Int,
        limit: Int
    ) async -> [String] {
        let safeOffset = max(0, offset)
        let safeLimit = max(0, limit)
        guard safeLimit > 0 else { return [] }

        if categoryId == IPTVCatalogService.recentCategoryId {
            return memoryPage(categoryId: categoryId, offset: safeOffset, limit: safeLimit)
        }

        let providers = IPTVProviderStore.enabledProviders
        if providers.count == 1,
           let provider = providers.first,
           let service = services[provider.id],
           safeLimit <= IPTVIndexedCatalogStore.maximumPageChannels {
            let sqlCategory = IPTVNamespacedID.localCategory(categoryId, providerId: provider.id)
            do {
                let page = try await service.indexedChannelIds(
                    categoryId: sqlCategory,
                    offset: safeOffset,
                    limit: safeLimit
                )
                if !page.isEmpty {
                    let global = page.map { IPTVNamespacedID.global($0, providerId: provider.id) }
                    // Garde-fou : si l’index local ne joint pas le store namespacé → mémoire.
                    if let first = global.first, channelsById[first] != nil {
                        return global
                    }
                } else if safeOffset == 0, memoryChannelCount(categoryId: categoryId) == 0 {
                    // Catégorie vraiment vide.
                    return []
                }
            } catch {
                // Repli mémoire — index SQLite absent / erreur.
            }
        }

        return memoryPage(categoryId: categoryId, offset: safeOffset, limit: safeLimit)
    }

    private func memoryChannelCount(categoryId: String?) -> Int {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else {
            return orderedIds.count
        }
        return channelsByCategoryId[categoryId]?.count ?? 0
    }

    private func memoryPage(categoryId: String?, offset: Int, limit: Int) -> [String] {
        let memory = orderedChannelIds(categoryId: categoryId)
        guard offset < memory.count else { return [] }
        let hi = min(memory.count, offset + limit)
        return Array(memory[offset..<hi])
    }

    func zap(from currentId: String, step: Int, categoryId: String? = nil) -> MediaItem? {
        ensureZapWorkspace(containing: currentId, categoryId: categoryId)
        guard let workspace = zapWorkspace, workspace.ids.count > 1,
              let index = workspace.indexById[currentId] else {
            return nil
        }
        let nextId = workspace.ids[(index + step + workspace.ids.count) % workspace.ids.count]
        guard let channel = channelsById[nextId] else { return nil }
        let pair = nowAndNext(for: nextId)
        return channel.asMediaItem(now: pair.now)
    }

    /// Voisines immédiates sur la liste de zapping. O(1) : pas de scan ni de copie du catalogue.
    /// `nil` des deux côtés si le workspace a moins de deux chaînes.
    func peekNeighbors(from channelId: String) -> (previous: IPTVChannel?, next: IPTVChannel?) {
        ensureZapWorkspace(containing: channelId)
        guard let workspace = zapWorkspace,
              let index = workspace.indexById[channelId],
              let pair = ZapNeighbors.indices(count: workspace.ids.count, current: index) else {
            return (nil, nil)
        }
        return (
            channelsById[workspace.ids[pair.previous]],
            channelsById[workspace.ids[pair.next]]
        )
    }

    /// Position 1-based dans le catalogue ordonné. `nil` si l’id est absent — aucun numéro inventé.
    func catalogChannelNumber(for id: String) -> Int? {
        guard let index = orderedIndexById[id] else { return nil }
        return index + 1
    }

    /// Invalidation workspace (changement de catégorie / catalogue).
    func invalidateZapWorkspace() {
        zapWorkspace = nil
    }

    /// Début d’un zap (ou d’une ouverture live) pour les durées AppLog. Pas de secret.
    func markZapStart() {
        let now = Date()
        zapEpoch = now
        zapStepAt = now
    }

    func logZap(_ step: String, fields: String = "") {
        guard let epoch = zapEpoch else { return }
        let now = Date()
        let elapsed = Int(now.timeIntervalSince(epoch) * 1000)
        let stepMs = zapStepAt.map { Int(now.timeIntervalSince($0) * 1000) } ?? elapsed
        zapStepAt = now
        let extra = fields.isEmpty ? "" : " \(fields)"
        AppLog.info("iptv", "zap \(step) step=\(stepMs)ms elapsed=\(elapsed)ms\(extra)")
    }

    func endZapTrace() {
        zapEpoch = nil
        zapStepAt = nil
    }
    func ensureZapWorkspace(containing currentId: String, categoryId: String? = nil) {
        let resolved = categoryId
            ?? Preferences.string(.liveGroup)
            ?? IPTVCatalogService.allCategoryId
        if let existing = zapWorkspace,
           existing.categoryId == resolved,
           existing.indexById[currentId] != nil {
            return
        }
        let sourceIds = orderedChannelIds(categoryId: resolved)
        let ids = Self.buildZapWorkingIds(
            currentId: currentId,
            sourceIds: sourceIds,
            categoryId: resolved,
            orderedIndexById: orderedIndexById,
            historyIds: ZapHistory.ids,
            recentIds: RecentChannels.ids
        )
        var indexById: [String: Int] = [:]
        indexById.reserveCapacity(ids.count)
        for (i, id) in ids.enumerated() {
            indexById[id] = i
        }
        zapWorkspace = ZapWorkspace(categoryId: resolved, ids: ids, indexById: indexById)
    }

    static func buildZapWorkingIds(
        currentId: String,
        sourceIds: [String],
        categoryId: String,
        orderedIndexById: [String: Int],
        historyIds: [String],
        recentIds: [String]
    ) -> [String] {
        if sourceIds.count <= maxZapWorkingSet, !sourceIds.isEmpty {
            return sourceIds
        }
        if categoryId == IPTVCatalogService.recentCategoryId {
            return sourceIds.isEmpty ? [currentId] : sourceIds
        }

        var built: [String] = []
        built.reserveCapacity(min(maxZapWorkingSet, 200))
        // Historique de zapping + récents d’abord (sous-ensemble borné, test O(1)).
        for id in historyIds + recentIds where built.count < maxZapWorkingSet {
            if id == currentId || orderedIndexById[id] != nil {
                built.append(id)
            }
        }

        let idx: Int?
        if categoryId == IPTVCatalogService.allCategoryId {
            idx = orderedIndexById[currentId]
        } else {
            idx = sourceIds.firstIndex(of: currentId)
        }
        if let idx, !sourceIds.isEmpty {
            let lo = max(0, idx - zapWindowRadius)
            let hi = min(sourceIds.count, idx + zapWindowRadius + 1)
            built.append(contentsOf: sourceIds[lo..<hi])
        }
        built.append(currentId)
        return Array(built.uniqued().prefix(maxZapWorkingSet))
    }

}
