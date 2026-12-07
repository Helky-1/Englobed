import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices
// MARK: - Load / library

extension HomeView {
    /// Re-fetch addon catalogs after 15 minutes; sooner returns keep the cached rows on screen.
    var catalogsNeedRefresh: Bool {
        guard let at = home.catalogsLoadedAt else { return home.libraries.isEmpty }
        return Date().timeIntervalSince(at) > 15 * 60
    }

    /// Retour onglet / foreground : catalogues si TTL dépassé, sinon rien (évite un pull à chaque focus).
    func refreshVisibleHome() async {
        if !home.hasContent || catalogsNeedRefresh {
            await load(.full)
        }
    }

    /// Rangée Accueil Live TV hors du chemin bibliothèque : une tâche, annulée avec la génération.
    /// Uniquement l’historique des chaînes lancées (`RecentChannels`), tranche bornée à 20.
    /// Pas de remplissage avec le catalogue — rangée masquée si historique vide.
    /// IPTV non configuré : aucune tâche.
    func startIPTVHomeRow(generation: Int) {
        // Un chargement dépassé ne doit pas annuler la tâche de la génération courante.
        guard generation == home.loadGeneration else { return }
        home.iptvHomeTask?.cancel()
        guard IPTVProviderStore.isConfigured else {
            home.iptvHomeTask = nil
            if !home.channels.isEmpty { home.channels = [] }
            if !home.airing.isEmpty { home.airing = [:] }
            return
        }
        let scale = displayScale
        home.iptvHomeTask = Task { @MainActor in
            await loadIPTVHomeRow(generation: generation, scale: scale)
        }
    }

    func loadIPTVHomeRow(generation: Int, scale: CGFloat) async {
        let limit = 20
        guard IPTVProviderStore.isConfigured else { return }
        let store = IPTVStore.shared
        if !store.isReady {
            await store.reload()
        }
        guard iptvWriteAllowed(generation) else { return }
        guard store.isReady else {
            home.channels = []
            home.airing = [:]
            return
        }
        let sliceIds = Array(
            RecentChannels.ids
                .filter { store.channel(id: $0) != nil }
                .prefix(limit)
        )
        guard !sliceIds.isEmpty else {
            guard iptvWriteAllowed(generation) else { return }
            home.channels = []
            home.airing = [:]
            return
        }
        publishIPTVHomeRow(sliceIds: sliceIds, store: store, generation: generation)
        let logoPixels = ImageMemoryCache.maxPixelSize(
            for: CGSize(width: Theme.px(160), height: Theme.px(90)),
            scale: scale
        )
        async let logos: Void = ImageMemoryCache.prefetch(
            store.logoURLs(for: sliceIds),
            maxPixelSize: logoPixels
        )
        await store.prefetchEPG(for: sliceIds)
        _ = await logos
        publishIPTVHomeRow(sliceIds: sliceIds, store: store, generation: generation)
    }

    /// Écrit `channels` / `airing` seulement si cette génération est toujours celle affichée.
    func publishIPTVHomeRow(sliceIds: [String], store: IPTVStore, generation: Int) {
        guard iptvWriteAllowed(generation) else { return }
        home.channels = sliceIds.compactMap { id in
            guard let channel = store.channel(id: id) else { return nil }
            return channel.asItem(now: store.nowAndNext(for: id).now)
        }
        home.airing = Dictionary(home.channels.compactMap { channel -> (String, Item)? in
            guard let programme = channel.currentProgram else { return nil }
            var item = Item(id: programme.id, name: programme.name, type: "Program")
            item.channelId = channel.id
            item.startDate = programme.startDate
            item.endDate = programme.endDate
            return (channel.id, item)
        }, uniquingKeysWith: { first, _ in first })
    }

    func iptvWriteAllowed(_ generation: Int) -> Bool {
        !Task.isCancelled && generation == home.loadGeneration
    }

    func playChannel(_ channel: Item) {
        RecentChannels.note(channel.id)
        choice = VersionChoice(item: channel, startMs: nil, mode: .straight)
    }

    /// An upcoming episode's show, or the title itself.
    func openShow(_ item: Item) {
        if let series = item.seriesId {
            openRoute(.item(Item(id: series, name: item.seriesName, type: "Series")))
        } else {
            openRoute(.item(item))
        }
    }

    func play(_ item: Item) {
        Task {
            if let next = await playChoice(
                for: item,
                session: session,
                requireReleased: prefs.markUnaired
            ) {
                choice = next
            } else if item.isSeries {
                // Pas d’épisode suivant : ouvrir la fiche plutôt que d’échouer silencieusement.
                openRoute(.item(item))
            }
        }
    }

    func load(_ mode: HomeLoadMode) async {
        guard session.authKey != nil else {
            home.loading = false
            home.error = L("Connectez-vous à Stremio pour voir vos catalogues.")
            return
        }
        await loadStremio(mode)
    }

    /// Traces Accueil (`AppLog` tag `home`) — lire dans Console / rapport de problème :
    /// `refreshAddons done` → (a) ; `placeholders n=` → (b) ; `row#` première fois → (c) ;
    /// chaque `row# order=… source=` → (d) ; `stream done` → (e) ; `loading=false` → (f).
    func loadStremio(_ mode: HomeLoadMode) async {
        let generation = home.advanceLoadGeneration()
        let loadStarted = Date()
        home.error = nil
        let hadContent = home.hasContent
        // Keep the previous screen while refreshing; squelettes seulement si vide (pas de spinner plein écran).
        if !hadContent { home.loading = true }

        // Hydrate disque (Session.init) remplit souvent `installed` : on ne bloque plus le cold start.
        // Filet si vraiment vide ; coalesce côté StremioServicesHost si TVApp refresh déjà en cours.
        if session.services.installed.isEmpty {
            await session.refreshAddons()
            AppLog.info("home", "refreshAddons done +\(homeMs(since: loadStarted))ms gen=\(generation)")
        }
        guard !Task.isCancelled, generation == home.loadGeneration else {
            if generation == home.loadGeneration {
                home.setCatalogPlaceholders([], generation: generation)
            }
            return
        }
        let addons = session.services.installed

        if mode == .libraryOnly, hadContent {
            home.setCatalogPlaceholders([], generation: generation)
            await refreshLibraryDerived(generation: generation)
            return
        }

        guard !addons.isEmpty else {
            home.setCatalogPlaceholders([], generation: generation)
            home.error = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            // tvOS focus : ne jamais blanker les rangées déjà à l’écran pendant un refresh.
            if !hadContent { home.libraries = [] }
            home.loading = false
            AppLog.info("home", "loading=false reason=no-addons +\(homeMs(since: loadStarted))ms")
            return
        }

        let placeholders = expectedCatalogPlaceholders(from: addons)
        home.setCatalogPlaceholders(placeholders, generation: generation)
        // Sortie squelette plein écran : placeholders ⇒ hasContent ⇒ HomeRowsStack progressif.
        if home.loading, !placeholders.isEmpty {
            home.loading = false
            AppLog.info("home", "loading=false reason=placeholders +\(homeMs(since: loadStarted))ms")
        }
        AppLog.info("home", "placeholders n=\(placeholders.count) +\(homeMs(since: loadStarted))ms gen=\(generation)")

        // Catalogues concurrence bornée ; publish coalescé (~180 ms) pour éviter le churn Focus.
        let catalogsTask = Task { @MainActor in
            var pending: [(order: Int, row: HomeRow)] = []
            var flushTask: Task<Void, Never>?
            var firstRealRowLogged = false
            let coalesceMs: UInt64 = 180
            defer { flushTask?.cancel() }

            @MainActor
            func applyLibraries(_ rows: [HomeRow]) {
                guard generation == home.loadGeneration else { return }
                // Garde la rangée déjà à l’écran tant que ce catalogue n’a pas réémis,
                // pour ne pas la remplacer par un squelette au milieu du flux.
                var merged = Dictionary(
                    home.libraries.map { ($0.id, $0) },
                    uniquingKeysWith: { _, latest in latest }
                )
                for row in rows { merged[row.id] = row }
                let next: [HomeRow] = home.catalogPlaceholders.isEmpty
                    ? rows
                    : home.catalogPlaceholders.compactMap { slot in
                        guard !slot.unavailable else { return nil }
                        return merged[slot.id]
                    }
                if !sameRows(next, home.libraries) { home.libraries = next }
                if home.loading, !next.isEmpty {
                    home.loading = false
                    AppLog.info("home", "loading=false reason=rows +\(homeMs(since: loadStarted))ms")
                }
            }

            @MainActor
            func schedulePublish(force: Bool) {
                let sorted = pending.sorted { $0.order < $1.order }.map(\.row)
                // Premier paint immédiat ; ensuite coalesce pour éviter le churn Focus.
                if force || home.libraries.isEmpty {
                    flushTask?.cancel()
                    flushTask = nil
                    applyLibraries(sorted)
                    return
                }
                guard flushTask == nil else { return }
                flushTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(coalesceMs))
                    guard !Task.isCancelled else { return }
                    applyLibraries(pending.sorted { $0.order < $1.order }.map(\.row))
                    flushTask = nil
                }
            }

            for await emission in session.services.catalogs.homeRowsStream(addons: addons) {
                guard !Task.isCancelled, generation == home.loadGeneration else { return pending }
                let order = emission.order
                let row = emission.row
                if emission.source == .unavailable || !emission.hasItems {
                    home.markCatalogUnavailable(id: row.id, generation: generation)
                    AppLog.info(
                        "home",
                        "row# order=\(order) source=unavailable id=\(row.id) +\(homeMs(since: loadStarted))ms"
                    )
                    continue
                }
                let catalog = StremioCatalogRef(
                    id: row.id,
                    title: "\(row.title) · \(row.addonName)",
                    baseURL: row.baseURL,
                    catalogType: row.catalogType,
                    catalogID: row.catalogID
                )
                let homeRow = HomeRow(
                    id: row.id,
                    title: "\(row.title) · \(row.addonName)",
                    items: StremioLibraryBridge.decorate(
                        row.metas.map { $0.asItem() },
                        using: session.services.library
                    ),
                    catalog: catalog,
                    // Uniquement les catalogues addon `type: tv` (Live Now, etc.) — pas movie/series.
                    wide: catalog.usesWidePosters
                )
                if let existing = pending.firstIndex(where: { $0.order == order }) {
                    pending[existing] = (order, homeRow)
                } else {
                    pending.append((order, homeRow))
                }
                let tag = firstRealRowLogged ? "row#" : "row# first"
                firstRealRowLogged = true
                AppLog.info(
                    "home",
                    "\(tag) order=\(order) source=\(emission.source.rawValue) items=\(row.metas.count) +\(homeMs(since: loadStarted))ms"
                )
                schedulePublish(force: false)
            }
            schedulePublish(force: true)
            AppLog.info("home", "stream done rows=\(pending.count) +\(homeMs(since: loadStarted))ms gen=\(generation)")
            return pending
        }
        home.adoptCatalogsTask(catalogsTask, generation: generation)
        defer {
            catalogsTask.cancel()
            if generation == home.loadGeneration {
                home.setCatalogPlaceholders([], generation: generation)
                home.loading = false
                AppLog.info("home", "loading=false reason=stream-end +\(homeMs(since: loadStarted))ms")
            }
        }

        // Library en parallèle des catalogues : ne retarde plus l’affichage des rangées.
        await withTaskCancellationHandler {
            await refreshLibraryDerived(generation: generation, stampCatalogs: false)
        } onCancel: {
            catalogsTask.cancel()
        }
        guard !Task.isCancelled, generation == home.loadGeneration else { return }

        let pending = await withTaskCancellationHandler {
            await catalogsTask.value
        } onCancel: {
            catalogsTask.cancel()
        }
        guard generation == home.loadGeneration else { return }
        let finalRows = pending.sorted { $0.order < $1.order }.map(\.row)
        if !sameRows(finalRows, home.libraries) { home.libraries = finalRows }
        home.catalogsLoadedAt = Date()
        await stampLibraryBadges()
        if finalRows.isEmpty && home.resume.isEmpty && home.nextUp.isEmpty {
            home.error = L("Nothing here yet. Add catalogs to your configuration.")
        }
    }

    func homeMs(since start: Date) -> Int {
        Int(Date().timeIntervalSince(start) * 1000)
    }

    /// Continue watching, Next up and “watched” badges — no catalog re-stream.
    /// La rangée IPTV part en parallèle : elle ne retarde plus `library.pull`.
    func refreshLibraryDerived(generation: Int, stampCatalogs: Bool = true) async {
        startIPTVHomeRow(generation: generation)
        guard generation == home.loadGeneration else { return }

        _ = try? await session.services.library.pull(force: false)
        guard generation == home.loadGeneration else { return }

        let resumeSeed = session.services.library.continueWatching()
        let requireReleased = prefs.markUnaired
        // Quick path : films tout de suite ; séries = cartes déjà validées (évite de
        // réafficher un épisode non diffusé le temps de l’enrichissement).
        let previousByID = Dictionary(
            home.resume.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let resumeQuick: [Item] = resumeSeed.compactMap { library in
            let id = library.state.video_id ?? library._id
            if library.type == "series" {
                guard let previous = previousByID[id] else { return nil }
                if requireReleased, !StremioLibraryBridge.isReleased(previous) { return nil }
                return previous
            }
            return StremioLibraryBridge.asContinueItem(library)
        }
        if resumeQuick != home.resume { home.resume = resumeQuick }
        saveTopShelfStremio(resumeQuick)
        if stampCatalogs { await stampLibraryBadges() }
        if !resumeQuick.isEmpty { home.loading = false }

        async let enrichedResume = StremioLibraryBridge.enrichContinueItems(
            resumeSeed,
            session: session,
            previous: home.resume,
            requireReleased: requireReleased
        )
        async let nextUpItems = StremioLibraryBridge.buildNextUp(
            library: session.services.library,
            session: session,
            requireReleased: requireReleased
        )
        let resumeItems = await enrichedResume
        let upNext = await nextUpItems
        guard generation == home.loadGeneration else { return }
        if resumeItems != home.resume { home.resume = resumeItems }
        if upNext != home.nextUp { home.nextUp = upNext }
        if stampCatalogs { await stampLibraryBadges() }
        saveTopShelfStremio(
            prefs.flag("mergeNextUp", false) ? mergeRows(resumeItems, upNext) : resumeItems,
            nextUp: prefs.flag("mergeNextUp", false) ? [] : upNext
        )
        if home.hasContent { home.loading = false }
    }

    /// Même id, titre et `wide` que la rangée publiée par `homeRowsStream`.
    func expectedCatalogPlaceholders(from addons: [InstalledAddon]) -> [HomeCatalogPlaceholder] {
        var rows: [HomeCatalogPlaceholder] = []
        for addon in addons {
            for catalog in addon.manifest.catalogs ?? [] where catalog.isHomeEligible {
                let title = catalog.name ?? catalog.id
                let ref = StremioCatalogRef(
                    id: "\(addon.id):\(catalog.catalogKey)",
                    title: "\(title) · \(addon.manifest.name)",
                    baseURL: addon.baseURL,
                    catalogType: catalog.type,
                    catalogID: catalog.id
                )
                rows.append(HomeCatalogPlaceholder(id: ref.id, title: ref.title, wide: ref.usesWidePosters))
            }
        }
        return rows
    }

    /// Badges vu / en cours : pour les séries, charge les ids épisodes (meta) afin de
    /// distinguer terminé (checkmark) vs en cours (barre / compteur restant).
    func stampLibraryBadges() async {
        guard !home.libraries.isEmpty else { return }
        let library = session.services.library
        var seriesIDs = Set<String>()
        for row in home.libraries {
            for item in row.items where item.isSeries {
                if let lib = library.item(matching: [item.stremioID], nameHint: item.name) {
                    seriesIDs.insert(item.stremioID)
                    seriesIDs.insert(lib._id)
                }
            }
        }
        let episodeIDsBySeries = await StremioLibraryBridge.episodeIDsBySeries(
            ids: Array(seriesIDs),
            session: session
        )
        let stamped = home.libraries.map { row in
            HomeRow(
                id: row.id,
                title: row.title,
                items: StremioLibraryBridge.decorate(
                    row.items,
                    using: library,
                    episodeIDsBySeries: episodeIDsBySeries
                ),
                catalog: row.catalog,
                wide: row.wide
            )
        }
        if !sameRows(stamped, home.libraries) { home.libraries = stamped }
    }

    func saveTopShelfStremio(_ items: [Item], nextUp: [Item] = []) {
        func entries(_ items: [Item]) -> [TopShelfStore.Entry] {
            items.prefix(12).map { item in
                let title = item.isEpisode
                    ? [item.seriesName, item.episodeCode].compactMap { $0 }.joined(separator: " · ")
                    : item.name ?? ""
                let progress = item.userData?.playedPercentage.map { $0 / 100 }
                return TopShelfStore.Entry(
                    id: item.id,
                    title: title,
                    image: ArtURL.seriesArtwork(item, height: 540),
                    progress: progress.flatMap { $0 > 0 ? $0 : nil }
                )
            }
        }
        var sections: [TopShelfStore.Section] = [
            .init(title: L("Continue watching"), entries: entries(items)),
        ]
        if !nextUp.isEmpty {
            sections.append(.init(title: L("Next up"), entries: entries(nextUp)))
        }
        TopShelfStore.save(.init(sections: sections))
        TVTopShelfContentProvider.topShelfContentDidChange()
    }

    /// Same rows, titles and titles in the same order, each as it was, its progress and watched
    /// mark included: nothing the screen would show differently.
    func sameRows(_ a: [HomeRow], _ b: [HomeRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { x, y in
            x.id == y.id && x.title == y.title && x.items == y.items && x.wide == y.wide
        }
    }
}
