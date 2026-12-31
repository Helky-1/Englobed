import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI
// MARK: - Providers / catalog load

extension IPTVStore {
    func providersChanged() {
        configured = IPTVProviderStore.isConfigured
        tearDownCatalog()
        epgSliceCache.clear()
        lastHydratedSliceFingerprint = nil
        epgSliceDirty = false
        error = nil
        providerErrors = [:]
        if configured {
            Task { await reload(force: true) }
        }
    }

    /// Compat ancien nom.
    func credentialsChanged() { providersChanged() }

    /// Vide caches EPG / catalogue IPTV (mémoire + disque) sans toucher aux fournisseurs.
    func clearCaches() {
        epgSliceCache.clear()
        lastHydratedSliceFingerprint = nil
        epgSliceDirty = false
        epgByChannel = [:]
        IPTVEPGSignal.shared.bump()
        if let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            for name in ["EnglobeD/iptv-epg", "EnglobeD/iptv-catalog"] {
                let dir = root.appendingPathComponent(name, isDirectory: true)
                try? FileManager.default.removeItem(at: dir)
            }
        }
        if configured {
            Task { await reload(force: true) }
        }
    }

    /// Recharge le catalogue. Coalescé : pas de double load concurrent ; `force` conserve l’UI
    /// pendant le refresh (pas de tear-down) sauf changement de providers.
    func reload(force: Bool = false) async {
        IPTVProviderStore.migrateIfNeeded()
        let providers = IPTVProviderStore.enabledProviders
        guard !providers.isEmpty else {
            configured = false
            tearDownCatalog()
            epgSliceCache.clear()
            lastHydratedSliceFingerprint = nil
            epgSliceDirty = false
            error = L("Configurez un fournisseur IPTV dans Réglages → IPTV.")
            loadProgress = nil
            loading = false
            return
        }
        configured = true

        if let existing = loadTask {
            if force { pendingForceReload = true }
            await existing.value
            if !force, !channelsById.isEmpty, !pendingForceReload { return }
            if let again = loadTask {
                await again.value
            }
            if !force, !channelsById.isEmpty, !pendingForceReload { return }
        }

        if !force, !channelsById.isEmpty, !pendingForceReload {
            return
        }
        cancelRevalidation()

        let runForce = force || pendingForceReload
        pendingForceReload = false

        loading = true
        if runForce {
            // Garde le catalogue affiché ; erreurs précédentes effacées pour un état clair.
            error = nil
            providerErrors = [:]
        } else {
            error = nil
            providerErrors = [:]
        }

        let total = providers.count
        loadProgress = IPTVLoadProgress(finished: 0, total: total, currentName: nil)

        let task = Task { @MainActor in
            let launchState = IPTVSignpost.begin("launch")
            defer { IPTVSignpost.end("launch", launchState) }

            let annotate = providers.count > 1
            for provider in providers {
                if services[provider.id] == nil || runForce {
                    services[provider.id] = makeCatalogService(for: provider)
                }
            }

            // First paint : hydratation disque en parallèle (sans attendre le réseau).
            if !runForce {
                struct WarmPaint: Sendable {
                    var provider: IPTVProvider
                    var snapshot: IPTVCatalogSnapshot
                }
                await withTaskGroup(of: WarmPaint?.self) { group in
                    for provider in providers {
                        guard let service = services[provider.id] else { continue }
                        group.addTask {
                            guard let warm = await service.hydrateFromDisk() else { return nil }
                            let namespaced = warm.namespaced(
                                forProvider: provider.id,
                                displayName: provider.name,
                                annotateCategories: annotate
                            )
                            return WarmPaint(provider: provider, snapshot: namespaced)
                        }
                    }
                    for await paint in group {
                        guard let paint else { continue }
                        await applyProviderSnapshot(
                            provider: paint.provider,
                            snapshot: paint.snapshot,
                            resetBarrier: false
                        )
                    }
                }
            }

            // `load` : disque frais → pas de réseau ; sinon SWR / réseau.
            var pendingRevalidate: [IPTVProvider] = []
            await withTaskGroup(of: ProviderLoadResult.self) { group in
                for provider in providers {
                    guard let service = services[provider.id] else { continue }
                    let providerCapture = provider
                    let forceCapture = runForce
                    group.addTask {
                        do {
                            let loaded = try await service.load(force: forceCapture)
                            let namespaced = loaded.namespaced(
                                forProvider: providerCapture.id,
                                displayName: providerCapture.name,
                                annotateCategories: annotate
                            )
                            let pending = await service.hasPendingRevalidation
                            return .success(providerCapture, namespaced, pending)
                        } catch {
                            let message = (error as? LocalizedError)?.errorDescription
                                ?? error.localizedDescription
                            return .failure(providerCapture, message)
                        }
                    }
                }

                var finished = 0
                for await result in group {
                    finished += 1
                    switch result {
                    case let .success(provider, snap, pending):
                        await applyProviderSnapshot(
                            provider: provider,
                            snapshot: snap,
                            resetBarrier: runForce
                        )
                        if pending { pendingRevalidate.append(provider) }
                        loadProgress = IPTVLoadProgress(
                            finished: finished,
                            total: total,
                            currentName: provider.name
                        )
                    case let .failure(provider, message):
                        providerErrors[provider.id] = message
                        loadProgress = IPTVLoadProgress(
                            finished: finished,
                            total: total,
                            currentName: provider.name
                        )
                    }
                }
            }

            if channelsById.isEmpty {
                let joined = providerErrors.values.joined(separator: " · ")
                error = joined.isEmpty
                    ? L("Aucun catalogue IPTV disponible.")
                    : joined
            } else {
                error = nil
            }
            loading = false
            loadProgress = nil

            // Revalidation SWR : n’attend pas pour libérer `loading` ; apply si empreinte change.
            for provider in pendingRevalidate {
                let service = services[provider.id]
                let name = provider.name
                let id = provider.id
                let child = Task { @MainActor in
                    guard !Task.isCancelled, let service,
                          let updated = await service.awaitBackgroundRevalidation() else { return }
                    guard !Task.isCancelled else { return }
                    let namespaced = updated.namespaced(
                        forProvider: id,
                        displayName: name,
                        annotateCategories: annotate
                    )
                    await self.applyProviderSnapshot(
                        provider: provider,
                        snapshot: namespaced,
                        resetBarrier: false
                    )
                }
                revalidateTasks.append(child)
            }
        }
        loadTask = task
        await task.value
        if loadTask == task {
            loadTask = nil
        }

        if !channelsById.isEmpty {
            hydrateEPGSliceFromDisk()
        }

        if pendingForceReload {
            pendingForceReload = false
            await reload(force: true)
        }
    }


    enum ProviderLoadResult: Sendable {
        case success(IPTVProvider, IPTVCatalogSnapshot, Bool)
        case failure(IPTVProvider, String)
    }

    /// Construction d’index hors MainActor (tests + apply).
    nonisolated static func buildIndex(snapshot: IPTVCatalogSnapshot) -> IPTVIndex {
        IPTVIndex.build(snapshot: snapshot)
    }
    func cancelRevalidation() {
        for task in revalidateTasks { task.cancel() }
        revalidateTasks.removeAll()
    }

    func tearDownCatalog(keepBarriersIfPlaying: Bool = false) {
        cancelRevalidation()
        invalidatePlayRequestPrefetch()
        channelsById = [:]
        orderedIds = []
        orderedIndexById = [:]
        channelsByCategoryId = [:]
        absoluteIndexCache = nil
        epgByChannel = [:]
        idsByProvider = [:]
        categoriesByProvider = [:]
        categories = []
        providerKinds = [:]
        maxConnectionsByProvider = [:]
        accountStatusByProvider = [:]
        services = [:]
        xmltvRetryNotBefore = nil
        xmltvGuideBootstrapDone = false
        zapWorkspace = nil
        providerContentFingerprints = [:]
        if !IPTVPlaybackResetPolicy.preservesLease(
            keepBarriersIfPlaying: keepBarriersIfPlaying,
            lease: lease
        ) {
            endCurrentPlayback()
            invalidatePlaybackOwners()
            barriers = [:]
            playbackBreakers = [:]
            epgBreakers = [:]
            breakerEventValidity.updateGeneration(UUID())
            lease = IPTVPlaybackLease()
            activePlaybackProviderId = nil
            isChangingChannel = false
            ZapPhaseModel.shared.set(.idle)
        }
        catalogRevision &+= 1
    }

    func playbackCircuitBreaker(for providerId: String) -> IPTVPlaybackCircuitBreaker {
        if let existing = playbackBreakers[providerId] { return existing }
        let created = IPTVPlaybackCircuitBreaker(validity: breakerEventValidity)
        playbackBreakers[providerId] = created
        return created
    }

    /// Breaker catalogue / EPG. Instance distincte de `playbackCircuitBreaker(for:)`.
    func epgBreaker(for providerId: String) -> IPTVCircuitBreaker {
        if let existing = epgBreakers[providerId] { return existing }
        let created = IPTVCircuitBreaker()
        epgBreakers[providerId] = created
        return created
    }
    func makeCatalogService(for provider: IPTVProvider) -> IPTVCatalogService {
        IPTVCatalogService(
            credentials: provider.credentials,
            breaker: epgBreaker(for: provider.id)
        )
    }

    func rebuildOrderedIndex() {
        var map: [String: Int] = [:]
        map.reserveCapacity(orderedIds.count)
        for (i, id) in orderedIds.enumerated() {
            map[id] = i
        }
        orderedIndexById = map
        absoluteIndexCache = nil
        zapWorkspace = nil
    }

    func rebuildOrderedIdsFromProviders() {
        var merged: [String] = []
        merged.reserveCapacity(channelsById.count)
        let providers = IPTVProviderStore.enabledProviders
        var seen = Set<String>()
        for provider in providers {
            for id in idsByProvider[provider.id] ?? [] where seen.insert(id).inserted {
                merged.append(id)
            }
        }
        for (providerId, ids) in idsByProvider where !providers.contains(where: { $0.id == providerId }) {
            for id in ids where seen.insert(id).inserted {
                merged.append(id)
            }
        }
        orderedIds = merged
        rebuildOrderedIndex()
    }

    func applyProviderSnapshot(
        provider: IPTVProvider,
        snapshot: IPTVCatalogSnapshot,
        resetBarrier: Bool
    ) async {
        let fingerprint = IPTVCatalogContentFingerprint.make(snapshot: snapshot)
        if providerContentFingerprints[provider.id] == fingerprint {
            applyProviderRuntimeMeta(provider: provider, snapshot: snapshot, resetBarrier: resetBarrier)
            return
        }

        let index = await Task.detached(priority: .userInitiated) {
            IPTVStore.buildIndex(snapshot: snapshot)
        }.value

        let applyState = IPTVSignpost.begin("catalog.apply")
        defer { IPTVSignpost.end("catalog.apply", applyState) }

        // Un seul échange MainActor : retire sans rebuild, fusionne l’index, un rebuild global.
        removeProviderChannels(providerId: provider.id, rebuildOrder: false)

        for (id, channel) in index.channelsById {
            channelsById[id] = channel
        }
        for (cat, ids) in index.channelsByCategoryId {
            channelsByCategoryId[cat] = ids
        }
        idsByProvider[provider.id] = index.orderedIds
        categoriesByProvider[provider.id] = index.categories
        rebuildOrderedIdsFromProviders()
        rebuildCategories()

        let epgChanged = mergeEPG(snapshot.epgByChannel, prefer: epgPreferChannelIds())
        applyProviderRuntimeMeta(provider: provider, snapshot: snapshot, resetBarrier: resetBarrier)
        providerContentFingerprints[provider.id] = fingerprint
        catalogRevision &+= 1
        if epgChanged {
            IPTVEPGSignal.shared.bump()
        }
    }

    func applyProviderRuntimeMeta(
        provider: IPTVProvider,
        snapshot: IPTVCatalogSnapshot,
        resetBarrier: Bool
    ) {
        providerKinds[provider.id] = snapshot.kind
        let maxConn = snapshot.maxConnections
        maxConnectionsByProvider[provider.id] = maxConn
        if let account = snapshot.accountStatus {
            accountStatusByProvider[provider.id] = account
        } else if snapshot.kind == .xtream {
            accountStatusByProvider[provider.id] = IPTVAccountStatus(maxConnections: maxConn)
        } else {
            accountStatusByProvider.removeValue(forKey: provider.id)
        }
        if IPTVPlaybackResetPolicy.shouldResetBarrier(
            resetBarrier: resetBarrier,
            leaseProviderId: lease.providerId,
            providerId: provider.id
        ) {
            barriers[provider.id] = IPTVConnectionBarrier(maxConnections: maxConn)
        } else if var existing = barriers[provider.id] {
            existing.maxConnections = maxConn
            barriers[provider.id] = existing
        } else {
            barriers[provider.id] = IPTVConnectionBarrier(maxConnections: maxConn)
        }
    }

    func removeProviderChannels(providerId: String, rebuildOrder: Bool = true) {
        let removed = idsByProvider.removeValue(forKey: providerId) ?? []
        let removedSet = Set(removed)
        for id in removed {
            channelsById.removeValue(forKey: id)
            epgByChannel.removeValue(forKey: id)
        }
        providerContentFingerprints.removeValue(forKey: providerId)
        accountStatusByProvider.removeValue(forKey: providerId)
        maxConnectionsByProvider.removeValue(forKey: providerId)
        providerKinds.removeValue(forKey: providerId)
        if let cats = categoriesByProvider.removeValue(forKey: providerId) {
            for cat in cats {
                channelsByCategoryId.removeValue(forKey: cat.id)
            }
        }
        channelsByCategoryId = channelsByCategoryId.filter { key, _ in !key.hasPrefix("\(providerId):") }
        if rebuildOrder {
            orderedIds.removeAll { removedSet.contains($0) }
            rebuildOrderedIndex()
        }
    }

    func rebuildCategories() {
        let providers = IPTVProviderStore.enabledProviders
        var merged: [IPTVCategory] = []
        merged.reserveCapacity(128)
        for provider in providers {
            merged.append(contentsOf: categoriesByProvider[provider.id] ?? [])
        }
        categories = merged
    }

    /// Fusion EPG + plafond : priorité `prefer`, conserve les autres catégories (retainOthers).
    /// - Returns: `true` si le cache a changé (contenu ou taille).
    func providersFingerprint() -> String {
        IPTVEPGSliceDiskCache.fingerprint(
            providers: IPTVProviderStore.enabledProviders.map { ($0.id, $0.credentials) }
        )
    }

}
