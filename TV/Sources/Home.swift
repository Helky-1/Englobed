import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices

// The web app's home as a TV shows it: Continue watching, Next up and each catalog.

/// What's partway through, then the next episodes, one card a show, most recently watched or aired first,
/// as Continue watching and Next up are merged for the home row.
func mergeRows(_ resume: [Item], _ nextUp: [Item]) -> [Item] {
    var seen = Set<String>()
    let kept = (resume + nextUp).filter { item in
        let keys = [item.id, item.seriesId].compactMap { $0 }
        guard !keys.contains(where: seen.contains) else { return false }
        seen.formUnion(keys)
        return true
    }
    // The later of when it was last watched and, for a next episode, when it aired (not still to come),
    // as the web app sorts it since Android v0.15.0; a next episode with no watch time stays last.
    let watched = { (item: Item) -> Date in
        guard let last = parseDate(item.aiostreams?.showWatchedAt ?? item.userData?.lastPlayedDate) else { return .distantPast }
        let aired = min(parseDate(item.premiereDate) ?? .distantPast, Date())
        return max(last, aired)
    }
    // Stable, so next episodes without a time stay after what's partway through.
    return kept.enumerated()
        .sorted { a, b in
            let (x, y) = (watched(a.element), watched(b.element))
            return x != y ? x > y : a.offset < b.offset
        }
        .map(\.element)
}

/// Full catalog pull vs library-only (Continue / Next up / badges) after a return or watch.
private enum HomeLoadMode {
    case full
    case libraryOnly
}

/// Debounce écritures `railFocus` — un focus carte ne frappe plus UserDefaults à chaque tick.
@MainActor
enum RailFocusMemory {
    private static var pending: [String: String] = [:]
    private static var flushTask: Task<Void, Never>?

    static func note(rowId: String, itemId: String) {
        pending[rowId] = itemId
        flushTask?.cancel()
        flushTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            flush()
        }
    }

    static func flush() {
        guard !pending.isEmpty else { return }
        let defaults = UserDefaults.standard
        var map = (defaults.dictionary(forKey: ShellStateRestore.railFocusKey) as? [String: String]) ?? [:]
        for (rowId, itemId) in pending {
            map = ShellStateRestore.notingRailFocus(map, rowId: rowId, itemId: itemId)
        }
        pending.removeAll()
        defaults.set(map, forKey: ShellStateRestore.railFocusKey)
    }
}

struct HomeView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var home: HomeStore
    @Environment(\.openRoute) private var openRoute
    @Environment(\.openPlace) private var openPlace
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var reachability = NetworkReachability.shared
    @State private var choice: VersionChoice?
    @Namespace private var homeScope

    private var phase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: home.hasContent,
            isLoading: home.loading,
            error: home.error
        )
    }

    var body: some View {
        ContentStateView(
            phase: phase,
            errorMessage: home.error,
            emptyMessage: L("Nothing here yet. Add catalogs to your configuration."),
            onRetry: { Task { await load(.full) } },
            skeletonCount: 8,
            skeletonStyle: .wide,
            loadingSkeleton: AnyView(HomeCatalogSkeletonList(placeholders: home.catalogPlaceholders))
        ) {
            ScrollView {
                HomeRowsStack(
                    merging: prefs.flag("mergeNextUp", false),
                    resume: home.resume,
                    nextUp: home.nextUp,
                    channels: home.channels,
                    airing: home.airing,
                    upcoming: home.upcoming,
                    libraries: home.libraries,
                    placeholders: home.catalogPlaceholders,
                    play: play,
                    playChannel: playChannel,
                    openShow: openShow,
                    openLive: { openPlace(.live) }
                )
            }
                .edgeToEdge()
                .focusScope(homeScope)
                .prefersDefaultFocus(true, in: homeScope)
        }
        // Shell garde Home monté (opacity) : `isActive` / scenePhase, pas seulement onAppear.
        .task(id: isActive) {
            guard isActive else { return }
            await refreshVisibleHome()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, isActive else { return }
            Task { await refreshVisibleHome() }
        }
        // Pop from detail / player: refresh watch rows only — catalogs stay until TTL.
        .refreshOnReturn {
            guard isActive else { return }
            await load(catalogsNeedRefresh ? .full : .libraryOnly)
        }
        .reloadOnWatchChange {
            guard isActive else { return }
            await load(.libraryOnly)
        }
        .playFlow($choice) {
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        }
    }

    /// Re-fetch addon catalogs after 15 minutes; sooner returns keep the cached rows on screen.
    private var catalogsNeedRefresh: Bool {
        guard let at = home.catalogsLoadedAt else { return home.libraries.isEmpty }
        return Date().timeIntervalSince(at) > 15 * 60
    }

    /// Retour onglet / foreground : catalogues si TTL dépassé, sinon rien (évite un pull à chaque focus).
    private func refreshVisibleHome() async {
        if !home.hasContent || catalogsNeedRefresh {
            await load(.full)
        }
    }

    /// Rangée Accueil Live TV hors du chemin bibliothèque : une tâche, annulée avec la génération.
    /// Uniquement l’historique des chaînes lancées (`RecentChannels`), tranche bornée à 20.
    /// Pas de remplissage avec le catalogue — rangée masquée si historique vide.
    /// IPTV non configuré : aucune tâche.
    private func startIPTVHomeRow(generation: Int) {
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

    private func loadIPTVHomeRow(generation: Int, scale: CGFloat) async {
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
    private func publishIPTVHomeRow(sliceIds: [String], store: IPTVStore, generation: Int) {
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

    private func iptvWriteAllowed(_ generation: Int) -> Bool {
        !Task.isCancelled && generation == home.loadGeneration
    }

    private func playChannel(_ channel: Item) {
        RecentChannels.note(channel.id)
        choice = VersionChoice(item: channel, startMs: nil, mode: .straight)
    }

    /// An upcoming episode's show, or the title itself.
    private func openShow(_ item: Item) {
        if let series = item.seriesId {
            openRoute(.item(Item(id: series, name: item.seriesName, type: "Series")))
        } else {
            openRoute(.item(item))
        }
    }

    private func play(_ item: Item) {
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

    private func load(_ mode: HomeLoadMode) async {
        guard session.authKey != nil else {
            home.loading = false
            home.error = L("Connectez-vous à Stremio pour voir vos catalogues.")
            return
        }
        await loadStremio(mode)
    }

    private func loadStremio(_ mode: HomeLoadMode) async {
        let generation = home.advanceLoadGeneration()
        home.error = nil
        let hasContent = home.hasContent
        // Keep the previous screen while refreshing; squelettes seulement si vide (pas de spinner plein écran).
        if !hasContent { home.loading = true }

        // Hydrate disque (Session.init) remplit souvent `installed` : on ne bloque plus le cold start.
        // Filet si vraiment vide ; coalesce côté StremioServicesHost si TVApp refresh déjà en cours.
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard !Task.isCancelled, generation == home.loadGeneration else {
            if generation == home.loadGeneration {
                home.setCatalogPlaceholders([], generation: generation)
            }
            return
        }
        let addons = session.services.installed

        if mode == .libraryOnly, hasContent {
            home.setCatalogPlaceholders([], generation: generation)
            await refreshLibraryDerived(generation: generation)
            return
        }

        guard !addons.isEmpty else {
            home.setCatalogPlaceholders([], generation: generation)
            home.error = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            // tvOS focus : ne jamais blanker les rangées déjà à l’écran pendant un refresh.
            if !hasContent { home.libraries = [] }
            home.loading = false
            return
        }

        home.setCatalogPlaceholders(expectedCatalogPlaceholders(from: addons), generation: generation)

        // Catalogues concurrence bornée ; publish coalescé (~180 ms) pour éviter le churn Focus.
        let catalogsTask = Task { @MainActor in
            var pending: [(order: Int, row: HomeRow)] = []
            var flushTask: Task<Void, Never>?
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
                    : home.catalogPlaceholders.compactMap { merged[$0.id] }
                if !sameRows(next, home.libraries) { home.libraries = next }
                if home.loading, !next.isEmpty { home.loading = false }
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

            for await (order, row) in session.services.catalogs.homeRowsStream(addons: addons) {
                guard generation == home.loadGeneration else { return pending }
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
                schedulePublish(force: false)
            }
            schedulePublish(force: true)
            return pending
        }
        defer {
            catalogsTask.cancel()
            if generation == home.loadGeneration {
                home.setCatalogPlaceholders([], generation: generation)
                home.loading = false
            }
        }

        // Library rows d’abord ; badges catalogues une fois le stream terminé (évite 2× rewrite).
        await refreshLibraryDerived(generation: generation, stampCatalogs: false)
        guard generation == home.loadGeneration else { return }

        let pending = await catalogsTask.value
        guard generation == home.loadGeneration else { return }
        let finalRows = pending.sorted { $0.order < $1.order }.map(\.row)
        if !sameRows(finalRows, home.libraries) { home.libraries = finalRows }
        home.catalogsLoadedAt = Date()
        await stampLibraryBadges()
        if finalRows.isEmpty && home.resume.isEmpty && home.nextUp.isEmpty {
            home.error = L("Nothing here yet. Add catalogs to your configuration.")
        }
    }

    /// Continue watching, Next up and “watched” badges — no catalog re-stream.
    /// La rangée IPTV part en parallèle : elle ne retarde plus `library.pull`.
    private func refreshLibraryDerived(generation: Int, stampCatalogs: Bool = true) async {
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
    private func expectedCatalogPlaceholders(from addons: [InstalledAddon]) -> [HomeCatalogPlaceholder] {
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
    private func stampLibraryBadges() async {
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

    private func saveTopShelfStremio(_ items: [Item], nextUp: [Item] = []) {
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
    private func sameRows(_ a: [HomeRow], _ b: [HomeRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { x, y in
            x.id == y.id && x.title == y.title && x.items == y.items && x.wide == y.wide
        }
    }
}

/// Stack Accueil isolée — valeurs passées (pas tout `HomeStore`) pour limiter l’invalidation.
private struct HomeRowsStack: View {
    let merging: Bool
    let resume: [Item]
    let nextUp: [Item]
    let channels: [Item]
    let airing: [String: Item]
    let upcoming: [Item]
    let libraries: [HomeRow]
    let placeholders: [HomeCatalogPlaceholder]
    let play: (Item) -> Void
    let playChannel: (Item) -> Void
    let openShow: (Item) -> Void
    let openLive: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var libraryByID: [String: HomeRow] {
        Dictionary(libraries.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    /// Tant que les squelettes sont affichés, chaque catalogue garde sa place.
    private var catalogEntries: [HomeCatalogSlot] {
        if placeholders.isEmpty {
            return libraries.map { HomeCatalogSlot(id: $0.id, row: $0, placeholder: nil) }
        }
        return placeholders.map { slot in
            HomeCatalogSlot(id: slot.id, row: libraryByID[slot.id], placeholder: slot)
        }
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: Theme.px(40)) {
            let continuing = merging ? mergeRows(resume, nextUp) : resume
            // Pas de bouton « Activity » ici — le rail / Continuer à regarder suffit.
            if !continuing.isEmpty {
                WideRow(title: L("Continue watching"), items: continuing, seriesArtwork: true, rowId: "home.continue", play: play) { EmptyView() }
                    .id("home.continue")
            }
            if !merging && !nextUp.isEmpty {
                WideRow(title: L("Next up"), items: nextUp, seriesArtwork: true, rowId: "home.nextup", play: play) { EmptyView() }
                    .id("home.nextup")
            }
            if !channels.isEmpty {
                HomeNowOnChannelsRow(channels: channels, play: playChannel) {
                    Button(action: openLive) {
                        Label(L("All channels"), systemImage: "play.tv")
                    }
                    .buttonStyle(SoftPillStyle())
                }
                .id("home.channels.now")
                LiveRow(channels: channels, airing: airing, play: playChannel) {
                    Button(action: openLive) {
                        Label(L("All channels"), systemImage: "play.tv")
                    }
                    .buttonStyle(SoftPillStyle())
                }
                .id("home.channels.live")
            }
            if !upcoming.isEmpty {
                WideRow(title: L("Upcoming"), items: upcoming, upcoming: true, play: openShow) { EmptyView() }
                    .id("home.upcoming")
            }
            ForEach(catalogEntries) { entry in
                catalogSlot(entry)
            }
        }
        // Même marge haute que `PageTitle` (Découvrir). Le shell décale déjà la page
        // sous la barre (`topBarInset`) et à droite du rail (`railInset`).
        .padding(.top, Theme.px(40))
        .padding(.bottom, Theme.px(64))
        .focusSection()
    }

    @ViewBuilder
    private func catalogSlot(_ entry: HomeCatalogSlot) -> some View {
        let loaded = entry.row != nil
        Group {
            if let row = entry.row {
                ItemRow(row: row)
                    .equatable()
            } else if let placeholder = entry.placeholder {
                SkeletonRow(title: placeholder.title, wide: placeholder.wide)
            }
        }
        .transition(.opacity)
        .animation(reduceMotion ? nil : Motion.ease(Motion.fast), value: loaded)
    }
}

/// Une place de catalogue : rangée réelle, ou squelette qui occupe la même position.
private struct HomeCatalogSlot: Identifiable {
    var id: String
    var row: HomeRow?
    var placeholder: HomeCatalogPlaceholder?
}

/// Rangée « En ce moment sur vos chaînes » — `nowAndNext` O(1), pas de fetch dans `body`.
private struct HomeNowOnChannelsRow<Action: View>: View {
    let channels: [Item]
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action
    @ObservedObject private var epg = IPTVEPGSignal.shared

    var body: some View {
        let _ = epg.revision
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(L("En ce moment sur vos chaînes")).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(channels) { channel in
                        HomeNowChannelCard(channel: channel) { play(channel) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
        }
        .focusSection()
    }
}

private struct HomeNowChannelCard: View {
    let channel: Item
    let action: () -> Void

    private static let size = CGSize(width: Theme.px(280), height: Theme.px(120))

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let pair = IPTVStore.shared.nowAndNext(for: channel.id, at: now)
            let remaining = pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: now) }
            Button(action: action) {
                HStack(spacing: Theme.px(12)) {
                    ChannelLogo(channel: channel, targetSize: CGSize(width: Theme.px(96), height: Theme.px(54)))
                        .frame(width: Theme.px(96), height: Theme.px(54))
                    VStack(alignment: .leading, spacing: Theme.px(6)) {
                        Text(channel.name ?? "")
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                        Text(pair.now?.title ?? L("Live"))
                            .font(Theme.font(Theme.xs))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                        PlaybackProgressBar(
                            progress: airedShare(from: pair.now?.start, to: pair.now?.end, now: now) * 100,
                            height: Theme.px(3),
                            capsule: true
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(Theme.px(12))
                .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                        .fill(Theme.gray900.opacity(0.7))
                )
            }
            .buttonStyle(CardStyle(radius: Theme.px(12)))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text([
                channel.channelNumber.map { L("Chaîne %@", $0) },
                channel.name,
                pair.now?.title,
                remaining.map { L("reste %ld minutes", $0) },
            ].compactMap { $0 }.joined(separator: ", ")))
        }
    }
}

/// A title's logo artwork where it has one; its name in large type otherwise.
struct TitleLogo: View {
    let item: Item
    let maxHeight: CGFloat
    let maxWidth: CGFloat
    let titleSize: CGFloat

    var body: some View {
        if let url = ArtURL.logo(item, width: Int(maxWidth * 2)) {
            CachedImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: .leading)
                case .failure:
                    title
                case .empty:
                    Color.clear.frame(width: maxWidth, height: maxHeight)
                }
            }
        } else {
            title
        }
    }

    private var title: some View {
        Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
            .font(Theme.font(titleSize, .bold))
            .lineLimit(2)
            .frame(maxWidth: Theme.px(640), alignment: .leading)
    }
}

/// `2025 • ★ 8.3 • Drama, Crime`, or an episode's code and name for the first part.
struct HeroMeta: View {
    let item: Item

    var body: some View {
        var chips: [MetaChip] = []
        if item.isEpisode {
            chips.append(.text(item.displayTitle))
        } else if let year = item.productionYear {
            chips.append(.text(String(year)))
        }
        if let score = item.communityRating, score > 0 {
            chips.append(.star(score))
        }
        if let genres = item.genres, !genres.isEmpty {
            chips.append(.text(genres.prefix(3).joined(separator: ", ")))
        }
        return MetaLine(chips: chips)
            .font(Theme.font(Theme.sm))
            .foregroundStyle(Theme.gray200)
    }
}

// MARK: - Rows

/// What's under way, as stills that play from the row: the web app's EpisodeRow.
/// `seriesArtwork` = cartes Logo & Artwork EngloB (Up Next / Continue Watching).
struct WideRow<Action: View>: View {
    let title: String
    let items: [Item]
    /// Cards with the day each airs, and how long until then.
    var upcoming = false
    /// Backdrop série + logo sur la carte (pas de légende sous la vignette).
    var seriesArtwork = false
    var rowId: String? = nil
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action
    @Namespace private var rowScope

    private var restoredId: String? {
        guard let rowId else { return nil }
        let map = (UserDefaults.standard.dictionary(forKey: ShellStateRestore.railFocusKey) as? [String: String]) ?? [:]
        let id = ShellStateRestore.railFocus(in: map, rowId: rowId)
        guard let id, items.contains(where: { $0.id == id }) else { return items.first?.id }
        return id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(title).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        WideCard(
                            item: item,
                            upcoming: upcoming,
                            seriesArtwork: seriesArtwork,
                            onFocused: {
                                guard let rowId else { return }
                                RailFocusMemory.note(rowId: rowId, itemId: item.id)
                            }
                        ) { play(item) }
                        .prefersDefaultFocus(item.id == restoredId, in: rowScope)
                        .onAppear {
                            PosterPrefetch.near(items: items, around: index, wide: true)
                        }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
            .focusScope(rowScope)
        }
        .focusSection()
    }
}

/// A 304 × 171 still with how far it got, its name and time left, and the episode or year under it.
/// Avec `seriesArtwork` : format EngloB Up Next (fond série, logo, chip SxxExx, barre de progression).
struct WideCard: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @FocusState private var focused: Bool
    let item: Item
    /// Not out yet: the air day over the still, and how long until it beside the name.
    var upcoming = false
    var seriesArtwork = false
    var onFocused: (() -> Void)? = nil
    let action: () -> Void

    private var airs: Date? { upcoming ? parseDate(item.premiereDate) : nil }
    /// Spoiler blur: an episode not started, until it has focus.
    private var hidden: Bool { chrome.blurSpoilers && item.unstarted && !focused && !seriesArtwork }

    static let size = CGSize(width: Theme.px(304), height: Theme.px(171))
    /// Un peu plus haut que 16:9 pour laisser la bande logo / chip (EngloB ~0.80 width scale).
    static let seriesSize = CGSize(width: Theme.px(280), height: Theme.px(196))

    private var cardSize: CGSize { seriesArtwork ? Self.seriesSize : Self.size }

    private var wideCardDetail: String {
        if item.isEpisode { return item.displayTitle }
        if let count = item.childCount, count > 0 { return L("%ld titles", count) }
        return item.productionYear.map(String.init) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    artwork
                        .frame(width: cardSize.width, height: cardSize.height)
                        .blur(radius: hidden ? Theme.px(12) : 0, opaque: true)
                        .animation(Motion.ease(Motion.base), value: hidden)
                        .overlay(alignment: .topLeading) {
                            if let airs {
                                Text(airs.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale)))
                                    .font(Theme.font(Theme.xs, .semibold))
                                    .padding(.horizontal, Theme.px(8))
                                    .padding(.vertical, Theme.px(3))
                                    .background(Capsule().fill(.black.opacity(0.75)))
                                    .padding(Theme.px(8))
                            }
                        }
                    if seriesArtwork {
                        seriesChrome
                    }
                    if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
                        PlaybackProgressBar(progress: progress)
                    }
                }
                .frame(width: cardSize.width, height: cardSize.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            .focused($focused)
            .onChange(of: focused) { _, on in
                if on {
                    cardFocused(item)
                    onFocused?()
                }
            }
            .itemMenu(item)
            if !seriesArtwork {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.isEpisode ? (item.seriesName ?? "") : (item.name ?? ""))
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: Theme.px(8))
                        if let until = airs.map(untilLabel) ?? item.timeLeft {
                            Text(until).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    Text(wideCardDetail)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .blur(radius: hidden ? Theme.px(5) : 0)
                        .animation(Motion.ease(Motion.base), value: hidden)
                }
                .padding(.horizontal, Theme.px(2))
                .frame(width: cardSize.width, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(wideCardAccessibilityLabel))
    }

    private var wideCardAccessibilityLabel: String {
        var parts: [String] = []
        if item.isEpisode {
            if let series = item.seriesName, !series.isEmpty { parts.append(series) }
            parts.append(item.displayTitle)
        } else if let name = item.name, !name.isEmpty {
            parts.append(name)
        }
        if let until = airs.map(untilLabel) ?? item.timeLeft { parts.append(until) }
        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
            parts.append("\(Int(progress.rounded())) %")
        }
        return parts.joined(separator: ", ")
    }

    private var artwork: some View {
        RemoteImage(
            url: seriesArtwork
                ? ArtURL.seriesArtwork(item, height: Int(cardSize.height * 2))
                : ArtURL.still(item, height: Int(cardSize.height * 2)),
            targetSize: cardSize
        )
    }

    /// Logo + chip épisode / temps restant, sur scrim bas (EngloB Continue Watching).
    private var seriesChrome: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.55), location: 0.82),
                    .init(color: .black.opacity(0.78), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(spacing: Theme.px(8)) {
                if let logo = ArtURL.logo(item, width: Int(cardSize.width * 1.4)) {
                    CachedImage(url: logo) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fit)
                                .frame(maxWidth: cardSize.width * 0.72, maxHeight: Theme.px(44))
                        default:
                            seriesTitleFallback
                        }
                    }
                } else {
                    seriesTitleFallback
                }
                HStack(spacing: Theme.px(8)) {
                    Image(systemName: "play.fill")
                        .font(.system(size: Theme.px(11), weight: .semibold))
                    if let count = item.childCount, count > 1 {
                        Text(L("%ld titles", count)).font(Theme.font(Theme.xs, .semibold))
                    } else if let code = item.episodeCode {
                        Text(code).font(Theme.font(Theme.xs, .semibold))
                    } else if let year = item.productionYear {
                        Text(String(year)).font(Theme.font(Theme.xs, .semibold))
                    }
                    if let left = item.timeLeft {
                        Text("·").font(Theme.font(Theme.xs))
                        Text(left).font(Theme.font(Theme.xs, .medium))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, Theme.px(10))
            }
            .padding(.horizontal, Theme.px(10))
            .padding(.bottom, Theme.px(14))
        }
        .allowsHitTesting(false)
    }

    private var seriesTitleFallback: some View {
        Text(item.isEpisode ? (item.seriesName ?? item.name ?? "") : (item.name ?? ""))
            .font(Theme.font(Theme.base, .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: cardSize.width * 0.85)
    }
}

/// How long until a date, as the web app's Upcoming row says it: today, tomorrow, in 5 days, in 3 weeks.
func untilLabel(_ date: Date) -> String {
    let calendar = Calendar.current
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day ?? 0
    switch days {
    case ..<1: return L("today")
    case 1: return L("tomorrow")
    case ..<14: return L("in %ld days", days)
    default: return L("in %ld weeks", Int((Double(days) / 7).rounded()))
    }
}

/// Channels as wide cards: the logo over a dark tile, the channel's name and what's on, with how far
/// through it is. Selecting one plays it live.
struct LiveRow<Action: View>: View {
    let channels: [Item]
    let airing: [String: Item]
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(L("Live TV")).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(channels) { channel in
                        ChannelCard(channel: channel, airing: airing[channel.id]) { play(channel) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
        }
        .focusSection()
    }
}

struct ChannelCard: View {
    let channel: Item
    let airing: Item?
    let action: () -> Void

    /// What's on: from the guide, else what the channel list sent along.
    private var programme: (name: String, start: Date?, end: Date?)? {
        if let airing { return (airing.name ?? "", airing.starts, airing.ends) }
        if let current = channel.currentProgram { return (current.name ?? "", current.starts, current.ends) }
        return nil
    }

    private var providerBadge: String? {
        channel.isChannel ? IPTVStore.shared.providerBadge(for: channel.id) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    ZStack(alignment: .topTrailing) {
                        Theme.gray900
                        ChannelLogo(channel: channel, targetSize: CGSize(width: Theme.px(160), height: Theme.px(90)))
                            .frame(width: Theme.px(160), height: Theme.px(90))
                        if let providerBadge {
                            IPTVProviderBadge(title: providerBadge)
                                .padding(Theme.px(6))
                        }
                    }
                    .frame(width: WideCard.size.width, height: WideCard.size.height)
                    if let programme {
                        PlaybackProgressBar(
                            progress: airedShare(from: programme.start, to: programme.end, now: Date()) * 100
                        )
                    }
                }
                .frame(width: WideCard.size.width, height: WideCard.size.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                HStack(spacing: Theme.px(6)) {
                    if let number = channel.channelNumber {
                        Text(number).foregroundStyle(Theme.gray400).monospacedDigit()
                    }
                    Text(channel.name ?? "").lineLimit(1)
                }
                .font(Theme.font(Theme.sm, .semibold))
                Text(programme?.name ?? L("Live"))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(1)
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: WideCard.size.width, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(channelCardAccessibilityLabel))
    }

    private var channelCardAccessibilityLabel: String {
        var parts: [String] = []
        if let number = channel.channelNumber { parts.append(L("Chaîne %@", number)) }
        if let name = channel.name, !name.isEmpty { parts.append(name) }
        if let programmeName = programme?.name, !programmeName.isEmpty { parts.append(programmeName) }
        if let end = programme?.end {
            let remaining = ZapProgress.remainingMinutes(end: end, now: Date())
            if remaining > 0 { parts.append(L("reste %ld minutes", remaining)) }
        }
        return parts.joined(separator: ", ")
    }
}

/// Pastille multi-source (nom provider) — visible seulement si ≥2 IPTV enabled.
struct IPTVProviderBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Theme.font(Theme.xs, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, Theme.px(6))
            .padding(.vertical, Theme.px(3))
            .background(Capsule().fill(.black.opacity(0.55)))
    }
}

