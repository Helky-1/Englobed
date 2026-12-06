import Combine
import EnglobeDCore
import Foundation
import IPTVKit
import SwiftUI

/// Signal EPG isolé — les tuiles / rangées guide s’y abonnent sans rebuild catalogue.
@MainActor
final class IPTVEPGSignal: ObservableObject {
    static let shared = IPTVEPGSignal()
    @Published private(set) var revision: UInt64 = 0

    func bump() {
        revision &+= 1
    }
}

/// Phase du zapping, isolée du catalogue : un changement ne reconstruit pas les vues qui observent `IPTVStore`.
@MainActor
final class ZapPhaseModel: ObservableObject {
    static let shared = ZapPhaseModel()

    @Published private(set) var phase: ZapPhase = .idle

    private init() {}

    func set(_ phase: ZapPhase) {
        guard self.phase != phase else { return }
        self.phase = phase
    }
}

/// Catalogue IPTV multi-providers.
///
/// Stratégie d’index (mémoire Apple TV) :
/// - `channelsById` : O(1) id namespacé → `IPTVChannel` (seule copie des objets chaîne).
/// - `channelsByCategoryId` : O(1) catégorie → `[channelId]` (pas de `filter` O(n) ni copie géante au rendu).
/// - `orderedIds` : parcours « all » par ids uniquement.
/// L’UI observe `catalogRevision` / métadonnées légères — jamais un `@Published` du tableau chaînes.
/// Prefetch EPG bump `IPTVEPGSignal` (pas `catalogRevision`) pour éviter de reconstruire l’index ids.
///
/// Politique d’ID : voir `IPTVChannel` (Xtream `stream_id`, M3U `tvg-id` / hash, puis `providerId:`).
@MainActor
final class IPTVStore: ObservableObject {
    static let shared = IPTVStore()

    @Published private(set) var categories: [IPTVCategory] = []
    @Published private(set) var loading = false
    @Published private(set) var loadProgress: IPTVLoadProgress?
    @Published private(set) var error: String?
    /// Erreurs isolées par provider (les autres continuent).
    @Published private(set) var providerErrors: [String: String] = [:]
    @Published private(set) var configured = IPTVProviderStore.isConfigured
    /// Incrémente à chaque merge **catalogue** — pas à chaque prefetch EPG.
    @Published private(set) var catalogRevision: UInt64 = 0

    private var services: [String: IPTVCatalogService] = [:]
    /// Miroir MainActor des échéances backoff XMLTV (max des providers) — UI sync.
    private var xmltvRetryNotBefore: Date?
    private var barriers: [String: IPTVConnectionBarrier] = [:]
    /// Coupe-circuit lecture / ban (429, 509, 403, max connections). Jamais alimenté par l’EPG.
    private var circuitBreakers: [String: IPTVCircuitBreaker] = [:]
    /// Coupe-circuit catalogue + EPG. Un échec ici ne bloque pas le zapping.
    private var epgBreakers: [String: IPTVCircuitBreaker] = [:]
    /// Créneau tenu par la lecture courante. `beginPlayback` / `endPlayback` sont appariés.
    private var lease = IPTVPlaybackLease()
    private var providerKinds: [String: IPTVSourceKind] = [:]
    private var maxConnectionsByProvider: [String: Int] = [:]
    /// Compte Xtream par provider (expiry / status) — pas de secrets.
    private var accountStatusByProvider: [String: IPTVAccountStatus] = [:]
    private var loadTask: Task<Void, Never>?
    /// Format concret du flux en cours (jamais `.auto` une fois résolu).
    private var liveFormat: IPTVStreamFormat = .ts
    /// Mode auto + Xtream : sonde TS 8 s puis un seul repli HLS sur le créneau tenu.
    private var liveAllowsHLSFallback = false
    private var liveDidFallback = false
    /// Repli HLS déjà réclamé (une seule construction d’URL, même si l’appelant ne l’utilise pas).
    private var liveFallbackClaimed = false
    /// Reprises « max connections » déjà consommées pour l’ouverture courante.
    private var maxConnectionRecoveries = 0
    /// Origine du zap en cours (durées AppLog). `nil` = pas de trace.
    private var zapEpoch: Date?
    private var zapStepAt: Date?
    /// Si un refresh forcé arrive pendant un load, enchaîner une seule passe `force` après.
    private var pendingForceReload = false
    private var activePlaybackProviderId: String?
    /// Attente créneau (grâce anti-ban) — UI « Changement de chaîne… ».
    @Published private(set) var isChangingChannel = false
    /// Plafond d’attente d’un créneau en grâce avant `lastPlayError`.
    private static let barrierWaitLimit: TimeInterval = 8

    /// Index O(1) par id namespacé — unique copie des objets chaîne.
    private var channelsById: [String: IPTVChannel] = [:]
    private var orderedIds: [String] = []
    /// Position dans `orderedIds` — voisinage O(1) sans scan du catalogue mondial.
    private var orderedIndexById: [String: Int] = [:]
    /// Index O(1) catégorie → ids (alias demandé : channelsByCategoryId).
    private var channelsByCategoryId: [String: [String]] = [:]
    private var epgByChannel: [String: [IPTVEPGEntry]] = [:]
    /// Catégories / canaux groupés par provider (pour unload ciblé).
    private var idsByProvider: [String: [String]] = [:]
    private var categoriesByProvider: [String: [IPTVCategory]] = [:]
    /// Empreinte contenu déjà appliquée par provider — skip apply + bump si identique.
    private var providerContentFingerprints: [String: IPTVCatalogContentFingerprint] = [:]

    /// Liste de zapping bornée + index O(1) (catégorie / récents / fenêtre — jamais tout le provider).
    private var zapWorkspace: ZapWorkspace?
    /// Dernière erreur de lecture IPTV (URL / barrière), pour l’UI — pas de fatalError.
    private(set) var lastPlayError: String?

    /// Tranche EPG disque (now/next cold start) — TTL aligné XMLTV.
    private let epgSliceCache = IPTVEPGSliceDiskCache()
    private var epgSliceDirty = false
    private var lastEPGSliceSave: Date?
    private var lastHydratedSliceFingerprint: String?
    private static let epgSliceSaveMinInterval: TimeInterval = 15

    /// Plafond liste de travail zapping.
    static let maxZapWorkingSet = 400
    /// Demi-fenêtre autour de la chaîne courante si la catégorie / « all » est énorme.
    private static let zapWindowRadius = 80

    var isReady: Bool { configured && !channelsById.isEmpty }

    /// Nombre total de chaînes en mémoire (pas de `@Published` dédié).
    var channelCount: Int { channelsById.count }

    /// Compat anciens call sites (Home / LiveTV) — vue légère, sans republier le tableau géant.
    var snapshot: IPTVCatalogSnapshot? {
        guard !channelsById.isEmpty else { return nil }
        let activeId = activePlaybackProviderId
            ?? IPTVProviderStore.enabledProviders.first?.id
        let kind: IPTVSourceKind = {
            if let activeId, let k = providerKinds[activeId] { return k }
            return providerKinds.values.contains(.xtream) ? .xtream : .m3u
        }()
        let maxConn = activeId.flatMap { maxConnectionsByProvider[$0] }
            ?? activeId.flatMap { barriers[$0]?.maxConnections }
            ?? 1
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: [],
            channelIdsByCategory: channelsByCategoryId,
            epgByChannel: epgByChannel,
            kind: kind,
            maxConnections: maxConn,
            providerId: activeId ?? ""
        )
    }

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
                Task { @MainActor in
                    guard let service,
                          let updated = await service.awaitBackgroundRevalidation() else { return }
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

    func refreshEPG(force: Bool = false, foregroundResume: Bool = false) async {
        guard !services.isEmpty else { return }
        let preferGlobal = epgPreferChannelIds()
        guard !preferGlobal.isEmpty || force else { return }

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

    private func syncXMLTVRetryMirror() async {
        var deadlines: [Date] = []
        for service in services.values {
            if let deadline = await service.xmltvRetryNotBefore() {
                deadlines.append(deadline)
            }
        }
        xmltvRetryNotBefore = deadlines.max()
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
            downloadFailedRetryMinutes: xmltvRetryMinutesRemaining(now: now)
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

        let missingPrefer = prefer.filter { id in
            (channelIds.contains(id) || RecentChannels.ids.contains(id))
                && (epgByChannel[id]?.count ?? 0) < programmeLimit
        }

        var byProvider: [String: [String]] = [:]
        for id in prefer {
            guard let channel = channelsById[id] else { continue }
            if missingPrefer.contains(id) || viewportMissing.contains(id) {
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
    private func logEPGAbsenceDiagnostics(for channelIds: [String], minProgrammes: Int) async {
        let missing = missingEPGIds(in: channelIds, minProgrammes: minProgrammes)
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
    /// Invariants (`IPTVPlaybackLease`) : `beginPlayback` et `endPlayback` sont appariés.
    /// `holdsSlot` n’est vrai qu’après un `open` réussi, jusqu’au `endPlayback` qui `close`.
    /// Un second `beginPlayback` pour le **même** provider pendant que le créneau est tenu
    /// retourne `true` sans second `open` (repli HLS, retry sur le flux courant).
    func beginPlayback(trigger: IPTVPlayTrigger = .confirmedSelection, providerId: String) async -> Bool {
        guard trigger == .confirmedSelection else { return false }
        if lease.begin(providerId: providerId) == .alreadyHeld {
            logZap("begin", fields: "wait=0ms reuse=1")
            return true
        }
        let breaker = circuitBreaker(for: providerId)
        guard await breaker.allowRequest() else {
            lastPlayError = L("Too many requests. Try again shortly.")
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
    func handleStreamOpenFailure(channelId: String, message: String) {
        let providerId = channel(id: channelId)?.providerId ?? activePlaybackProviderId
        if let signal = IPTVStreamBanSignal.classify(message: message) {
            lastPlayError = L("Too many requests. Try again shortly.")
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

    func channel(id: String) -> IPTVChannel? {
        channelsById[id]
    }

    /// Chaînes déjà indexées pour ce fournisseur (O(1), pas d’appel réseau).
    func channelCount(for providerId: String) -> Int {
        idsByProvider[providerId]?.count ?? 0
    }

    /// `true` si le coupe-circuit lecture bloque encore. Lecture locale, pas de réseau.
    func playbackBreakerIsOpen(providerId: String) async -> Bool {
        await circuitBreaker(for: providerId).allowRequest() == false
    }

    /// Découpe les fournisseurs. `cap >= count` (ou `Int.max`) = un seul lot, comme avant.
    private static func epgProviderBatches(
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

    private func buildPlayRequest(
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

    private func applyPlayURLError(_ error: IPTVError, providerId: String, releaseLease: Bool) {
        if releaseLease { endPlayback() }
        switch error {
        case .circuitOpen:
            lastPlayError = L("Too many requests. Try again shortly.")
        case .httpStatus(let code) where IPTVStreamBanSignal.isImmediateTripStatus(code):
            lastPlayError = L("Too many requests. Try again shortly.")
            let breaker = circuitBreaker(for: providerId)
            Task { await breaker.recordFailure(statusCode: code, retryAfter: nil, forceOpen: true) }
        default:
            lastPlayError = L("This channel didn't play.")
        }
        AppLog.warn("iptv", "play URL failed: \(error.localizedDescription)")
        // Prefetch (`releaseLease == false`) : ne pas clôturer la trace / phase zap.
        if releaseLease {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
    }

    private func applyPlayURLFailure(_ error: Error, providerId: String, releaseLease: Bool) {
        if releaseLease { endPlayback() }
        if let signal = IPTVStreamBanSignal.classify(message: error.localizedDescription) {
            lastPlayError = L("Too many requests. Try again shortly.")
            let breaker = circuitBreaker(for: providerId)
            Task {
                await breaker.recordFailure(
                    statusCode: signal.statusCode,
                    retryAfter: signal.retryAfter,
                    forceOpen: true
                )
            }
        } else {
            lastPlayError = L("This channel didn't play.")
        }
        AppLog.warn("iptv", "play URL failed: \(error.localizedDescription)")
        if releaseLease {
            endZapTrace()
            ZapPhaseModel.shared.set(.idle)
        }
    }

    /// Suivant / précédent sur la liste de travail bornée — lookup O(1) via index.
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

    func epgEntries(for channelId: String) -> [IPTVEPGEntry] {
        epgByChannel[channelId] ?? []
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

    // MARK: - Private

    private func prepareLiveFormat(providerId: String) {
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

    private enum ProviderLoadResult: Sendable {
        case success(IPTVProvider, IPTVCatalogSnapshot, Bool)
        case failure(IPTVProvider, String)
    }

    /// Construction d’index hors MainActor (tests + apply).
    nonisolated static func buildIndex(snapshot: IPTVCatalogSnapshot) -> IPTVIndex {
        IPTVIndex.build(snapshot: snapshot)
    }

    private func epgPreferChannelIds() -> [String] {
        let group = UserDefaults.standard.string(forKey: "live.group")
        let visible = orderedChannelIds(categoryId: group).prefix(80)
        return Array((RecentChannels.ids + visible).uniqued().prefix(IPTVCatalogService.maxCachedEPGChannels))
    }

    private func tearDownCatalog(keepBarriersIfPlaying: Bool = false) {
        channelsById = [:]
        orderedIds = []
        orderedIndexById = [:]
        channelsByCategoryId = [:]
        epgByChannel = [:]
        idsByProvider = [:]
        categoriesByProvider = [:]
        categories = []
        providerKinds = [:]
        maxConnectionsByProvider = [:]
        accountStatusByProvider = [:]
        services = [:]
        xmltvRetryNotBefore = nil
        zapWorkspace = nil
        providerContentFingerprints = [:]
        if !keepBarriersIfPlaying || activePlaybackProviderId == nil {
            barriers = [:]
            circuitBreakers = [:]
            epgBreakers = [:]
            lease = IPTVPlaybackLease()
            activePlaybackProviderId = nil
        }
        catalogRevision &+= 1
    }

    private func circuitBreaker(for providerId: String) -> IPTVCircuitBreaker {
        if let existing = circuitBreakers[providerId] { return existing }
        let created = IPTVCircuitBreaker()
        circuitBreakers[providerId] = created
        return created
    }

    /// Breaker catalogue / EPG. Instance distincte de `circuitBreaker(for:)`.
    private func epgBreaker(for providerId: String) -> IPTVCircuitBreaker {
        if let existing = epgBreakers[providerId] { return existing }
        let created = IPTVCircuitBreaker()
        epgBreakers[providerId] = created
        return created
    }

    private func makeCatalogService(for provider: IPTVProvider) -> IPTVCatalogService {
        IPTVCatalogService(
            credentials: provider.credentials,
            breaker: epgBreaker(for: provider.id)
        )
    }

    /// Construit / rafraîchit la liste de travail bornée + index O(1).
    private func ensureZapWorkspace(containing currentId: String, categoryId: String? = nil) {
        let resolved = categoryId
            ?? UserDefaults.standard.string(forKey: "live.group")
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

    private static func buildZapWorkingIds(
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

    /// Un seul passage orderedIds → orderedIndexById (plus de double rebuild apply/remove).
    private func rebuildOrderedIndex() {
        var map: [String: Int] = [:]
        map.reserveCapacity(orderedIds.count)
        for (i, id) in orderedIds.enumerated() {
            map[id] = i
        }
        orderedIndexById = map
        zapWorkspace = nil
    }

    private func rebuildOrderedIdsFromProviders() {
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

    private func applyProviderSnapshot(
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

    private func applyProviderRuntimeMeta(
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
        if resetBarrier, activePlaybackProviderId != provider.id {
            barriers[provider.id] = IPTVConnectionBarrier(maxConnections: maxConn)
        } else if var existing = barriers[provider.id] {
            existing.maxConnections = maxConn
            barriers[provider.id] = existing
        } else {
            barriers[provider.id] = IPTVConnectionBarrier(maxConnections: maxConn)
        }
    }

    private func removeProviderChannels(providerId: String, rebuildOrder: Bool = true) {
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

    private func rebuildCategories() {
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
    @discardableResult
    private func mergeEPG(_ map: [String: [IPTVEPGEntry]], prefer: [String]) -> Bool {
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

    private func providersFingerprint() -> String {
        IPTVEPGSliceDiskCache.fingerprint(
            providers: IPTVProviderStore.enabledProviders.map { ($0.id, $0.credentials) }
        )
    }

    /// Restaure la tranche EPG disque si empreinte providers + TTL OK (après catalogue).
    private func hydrateEPGSliceFromDisk() {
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

    private func saveEPGSliceIfNeeded(force: Bool) {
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

/// Liste de travail zapping : ids bornés + index O(1).
private struct ZapWorkspace {
    var categoryId: String
    var ids: [String]
    var indexById: [String: Int]
}

/// Historique simple des chaînes zappées / jouées (sous-ensemble borné pour le workspace).
enum ZapHistory {
    private static let key = "live.zapHistory"
    private static let limit = 40

    static var ids: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    /// Dernière chaîne autre que `current`. Pas de nouvelle persistance.
    static func previousId(excluding current: String) -> String? {
        ids.first { $0 != current }
    }

    static func note(_ id: String) {
        UserDefaults.standard.set(
            Array(([id] + ids.filter { $0 != id }).prefix(limit)),
            forKey: key
        )
    }
}

private extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        var out: [Element] = []
        for element in self {
            if seen.insert(element).inserted {
                out.append(element)
            }
        }
        return out
    }
}

extension IPTVChannel {
    func asMediaItem(now: IPTVEPGEntry? = nil) -> MediaItem {
        var item = MediaItem(id: id, name: name, type: MediaKind.channel.rawValue)
        if let logoURL {
            item.imageTags = ["primary": logoURL.absoluteString]
        }
        if let now {
            item.currentProgram = Programme(
                id: now.id,
                name: now.title,
                episodeTitle: nil,
                startDate: ISO8601DateFormatter().string(from: now.start),
                endDate: ISO8601DateFormatter().string(from: now.end)
            )
            item.overview = now.summary
        }
        item.locationType = "File"
        return item
    }

    /// Compat anciens call sites.
    func asItem(now: IPTVEPGEntry? = nil) -> MediaItem { asMediaItem(now: now) }
}
