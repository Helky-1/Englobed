import EnglobeDCore
import IPTVKit
import Observation
import os
import SwiftUI

/// Chaînes récemment jouées sur cet Apple TV.
enum RecentChannels {
    private static let limit = 30

    static var ids: [String] { Preferences.stringArray(.liveRecent) ?? [] }

    static func note(_ id: String) {
        Preferences.set(Array(([id] + ids.filter { $0 != id }).prefix(limit)), for: .liveRecent)
        Preferences.set(id, for: .liveLastChannel)
    }
}

/// Prefetch EPG hors `@State` de la page — `busy` + couverture viewport (bandeau), pas chaque slice.
@Observable
@MainActor
final class LiveEPGPrefetchController {
    private(set) var busy = false
    private(set) var coveredCount = 0
    private(set) var targetCount = 0

    @ObservationIgnored private var pending: (ids: [String], limit: Int)?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var drainTask: Task<Void, Never>?
    @ObservationIgnored private var lastKey: String?
    /// Latence tuile → premier programme (tranche visible). Une fois par session Live.
    @ObservationIgnored private var firstProgrammeSignpost: OSSignpostIntervalState?
    @ObservationIgnored private var firstProgrammeStartedAt: Date?
    @ObservationIgnored private var firstProgrammeLogged = false

    func request(ids: [String], limit: Int) {
        guard !ids.isEmpty else { return }
        let key = "\(ids.first ?? "")|\(ids.last ?? "")|\(ids.count)|\(limit)"
        pending = (ids, limit)
        targetCount = ids.count
        coveredCount = ids.count - IPTVStore.shared.missingEPGIds(in: ids, minProgrammes: limit).count
        beginFirstProgrammeLatencyIfNeeded(ids: ids)
        if key == lastKey, running || busy { return }
        lastKey = key
        guard !running else { return }
        drainTask = Task { await drain() }
    }

    /// Onglet quitté ou écran démonté : pas de prefetch orphelin.
    func cancel() {
        drainTask?.cancel()
        drainTask = nil
        pending = nil
    }

    private func drain() async {
        running = true
        busy = true
        defer {
            running = false
            busy = false
        }
        while let next = pending {
            if Task.isCancelled { return }
            pending = nil
            targetCount = next.ids.count
            await IPTVStore.shared.prefetchEPG(for: next.ids, limit: next.limit)
            if Task.isCancelled { return }
            coveredCount = next.ids.count
                - IPTVStore.shared.missingEPGIds(in: next.ids, minProgrammes: next.limit).count
            completeFirstProgrammeLatencyIfNeeded(ids: next.ids)
        }
        // Vague terminée sans programme : ferme le signpost pour éviter un intervalle ouvert.
        abandonFirstProgrammeLatencyIfNeeded()
    }

    private func beginFirstProgrammeLatencyIfNeeded(ids: [String]) {
        guard !firstProgrammeLogged, firstProgrammeStartedAt == nil else { return }
        let hasAnyProgramme = ids.contains { !IPTVStore.shared.epgEntries(for: $0).isEmpty }
        if hasAnyProgramme {
            // Tranche déjà peinte avec un programme (ex. tranche disque) — pas de latence utile.
            firstProgrammeLogged = true
            return
        }
        firstProgrammeStartedAt = Date()
        firstProgrammeSignpost = IPTVSignpost.begin("epg.firstProgramme")
    }

    private func completeFirstProgrammeLatencyIfNeeded(ids: [String]) {
        guard !firstProgrammeLogged, let started = firstProgrammeStartedAt else { return }
        let hasProgramme = ids.contains { id in
            !IPTVStore.shared.epgEntries(for: id).isEmpty
        }
        guard hasProgramme else { return }
        firstProgrammeLogged = true
        if let state = firstProgrammeSignpost {
            IPTVSignpost.end("epg.firstProgramme", state)
            firstProgrammeSignpost = nil
        }
        let ms = max(0, Int(Date().timeIntervalSince(started) * 1_000))
        AppLog.info("iptv", "epg.firstProgramme \(ms)ms")
    }

    private func abandonFirstProgrammeLatencyIfNeeded() {
        guard !firstProgrammeLogged, firstProgrammeSignpost != nil else { return }
        if let state = firstProgrammeSignpost {
            IPTVSignpost.end("epg.firstProgramme", state)
            firstProgrammeSignpost = nil
        }
        firstProgrammeStartedAt = nil
    }
}

/// Viewport guide sans `@State` Set — mute la classe ne reconstruit pas le LazyVStack.

/// Logo de chaîne (URL absolue), sinon tuile teintée + initiales (cadre fixe).
struct ChannelLogo: View {
    let channel: Item
    /// Taille d’affichage pour downsample ImageIO (évite bitmaps plein écran en grille).
    var targetSize: CGSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        ZStack {
            fallbackTile
            if let url = logoURL {
                CachedImage(url: url, targetSize: targetSize) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().padding(Theme.px(6))
                    case .failure, .empty:
                        Color.clear
                    }
                }
            }
        }
        .frame(width: targetSize.width, height: targetSize.height)
        .clipShape(.rect(cornerRadius: Theme.px(8)))
    }

    private var logoURL: URL? {
        ArtURL.poster(channel, height: 180)
            ?? IPTVLogoURL.resolve(channel.tag("Primary"))
    }

    private var fallbackTile: some View {
        let name = channel.name ?? ""
        let hue = ChannelLogoTint.hue(forName: name)
        let initials = channel.channelNumber
            ?? String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
        return ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .fill(Color(hue: hue, saturation: 0.42, brightness: 0.28))
            Text(initials.isEmpty ? "?" : String(initials.prefix(3)))
                .font(Theme.font(Theme.base, .semibold))
                .foregroundStyle(Theme.gray200)
        }
    }
}

// Live TV IPTV (Xtream / M3U) : liste now/next ou guide fenêtré. Sélection confirmée uniquement.

struct LiveTVView: View {
    @Bindable var iptv = IPTVStore.shared
    @Bindable var reachability = NetworkReachability.shared
    @State var epgPrefetch = LiveEPGPrefetchController()
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.isShellPlaceActive) var isActive
    @Environment(\.displayScale) var displayScale

    /// Hydratés hors `body` via `hydrateLivePrefsIfNeeded` (PrefKey / Preferences).
    @State var group = IPTVCatalogService.allCategoryId
    @State var guide = false
    @State var guideHours = 12
    @State var guideDayOffset = 0
    @State var choice: VersionChoice?
    /// Index O(1) **absolu** dans la catégorie — uniquement pour la slice rendue.
    @State var channelIndexById: [String: Int] = [:]
    /// Ids passés à `ForEach` (fenêtre UI si catégorie > softCap).
    @State var renderedChannelIds: [String] = []
    @State var uiWindow = LiveTVChannelUIWindow.make(totalCount: 0, preferredIndex: nil)
    /// Scope page ; focus chaînes / rail vivent dans leurs enfants (B2).
    @Namespace private var liveScope
    @State var lastPlayAt: TimeInterval?
    /// Logos hors écran. Annulé quand Live TV n’est plus l’onglet visible.
    @State var logoPrefetchTask: Task<Void, Never>?
    @State var guideSeedTask: Task<Void, Never>?
    @State var epgResumeTask: Task<Void, Never>?
    @State var pairingIPTV = false
    @State var livePrefsHydrated = false
    @State var preferredChannelSeed: String?
    @State var windowApplyTask: Task<Void, Never>?
    /// Index demandé pendant le debounce d’apply fenêtre.
    @State var pendingWindowExpandIndex: Int?

    static let guideHourOptions = [6, 12, 24]

    var preferredChannelId: String? {
        let last = preferredChannelSeed ?? RecentChannels.ids.first
        if let last, channelIndexById[last] != nil { return last }
        if let last, iptv.channelAbsoluteIndex(last, categoryId: group) != nil { return last }
        return renderedChannelIds.first ?? channelIds.first
    }

    func hydrateLivePrefsIfNeeded() {
        guard !livePrefsHydrated else { return }
        livePrefsHydrated = true
        group = Preferences.string(.liveGroup) ?? IPTVCatalogService.allCategoryId
        guide = Preferences.string(.liveView) == "guide"
        guideHours = Self.clampedHours(Preferences.object(.liveGuideHours) as? Int)
        preferredChannelSeed = Preferences.string(.liveLastChannel)
    }

    var livePhase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: uiWindow.totalCount > 0,
            isLoading: iptv.loading && uiWindow.totalCount == 0,
            error: iptv.error
        )
    }

    var categories: [IPTVCategory] {
        var list: [IPTVCategory] = [
            IPTVCategory(id: IPTVCatalogService.allCategoryId, name: L("All channels")),
        ]
        if !RecentChannels.ids.isEmpty {
            list.append(IPTVCategory(id: IPTVCatalogService.recentCategoryId, name: L("Recent")))
        }
        list.append(contentsOf: iptv.categories)
        return list
    }

    /// Ids de la catégorie courante uniquement (pas de copie d’objets à chaque accès).
    var channelIds: [String] {
        _ = iptv.catalogRevision
        return iptv.orderedChannelIds(categoryId: group)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                PageTitle(text: L("Live TV"))
                iptvContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .edgeToEdge()
        .focusScope(liveScope)
        .prefersDefaultFocus(true, in: liveScope)
        .playFlow($choice)
        // Coalescé dans IPTVStore : no-op si déjà chargé (évite double load avec Shell).
        .task(id: isActive) {
            guard isActive else { return }
            hydrateLivePrefsIfNeeded()
            await iptv.reload(force: false)
        }
        .task(id: "\(group)|\(isActive)") {
            guard isActive else { return }
            hydrateLivePrefsIfNeeded()
            Preferences.set(group, for: .liveGroup)
            guideDayOffset = 0
            iptv.invalidateZapWorkspace()
            await resetUIWindow()
            // EPG retenu cross-catégorie : skip si le viewport a déjà assez de programmes.
            await seedEPGPrefetch(onlyIfUnderCovered: true)
        }
        .task(id: iptv.catalogRevision) {
            guard isActive, livePrefsHydrated else { return }
            // Catalogue seulement — le prefetch EPG ne bump plus cette révision.
            await resetUIWindow()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .inactive {
                iptv.flushEPGSliceToDisk()
                return
            }
            guard phase == .active, isActive else { return }
            // TTL + visibles/récents uniquement — pas de guide complet.
            scheduleEPGResume()
        }
        .onChange(of: guide) { _, value in
            Preferences.set(value ? "guide" : "list", for: .liveView)
            // Liste→guide : besoin de plus de programmes ; guide→liste : no-op si déjà couvert.
            scheduleGuideSeed(onlyIfUnderCovered: false)
        }
        .onChange(of: guideHours) { _, value in
            Preferences.set(value, for: .liveGuideHours)
            // Fenêtre horaire : données déjà en cache si couverture guide max — skip seed.
            scheduleGuideSeed(onlyIfUnderCovered: true)
        }
        .onChange(of: guideDayOffset) { _, _ in
            scheduleGuideSeed(onlyIfUnderCovered: true)
        }
        .onChange(of: isActive) { _, active in
            if !active { cancelLiveTasks() }
        }
        .onDisappear { cancelLiveTasks() }
        .refreshable {
            await refreshCatalogAndEPG()
        }
        .fullScreenCover(isPresented: $pairingIPTV) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                IPTVPairingPanel(editingProviderId: nil) {
                    IPTVStore.shared.providersChanged()
                    pairingIPTV = false
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { pairingIPTV = false }
            .presentationBackground(.clear)
        }
    }

    @ViewBuilder
    var iptvContent: some View {
        if !iptv.configured {
            LiveTVEmptyProviderCard(onAdd: { pairingIPTV = true })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .pagePadding()
        } else {
            // Sidebar + panneau : rail focusScope propre ; guide/grille Equatable (↑↓ rail ≠ rebuild).
            HStack(alignment: .top, spacing: 0) {
                LiveTVCategoryRail(categories: categories, group: $group)
                liveTVMainPanel
                    // Panneau flexible : le guide ne doit pas élargir le HStack hors écran.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Contrôles + grille / guide — hors rail ; contenu lourd isolé via `.equatable()`.
    @ViewBuilder
    var liveTVMainPanel: some View {
        VStack(alignment: .leading, spacing: Theme.px(20)) {
            LiveTVControlsBar(
                guide: $guide,
                guideHours: $guideHours,
                guideDayOffset: $guideDayOffset,
                guideHourOptions: Self.guideHourOptions,
                guideDayCaption: guideDayCaption,
                refreshDisabled: iptv.loading || epgPrefetch.busy,
                prefetchBusy: epgPrefetch.busy,
                onRefresh: { Task { await refreshCatalogAndEPG() } }
            )
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)

            LiveTVStatusHeader(
                channelCount: uiWindow.totalCount > 0 ? uiWindow.totalCount : iptv.channelCount,
                allChannelsCount: iptv.channelCount,
                progress: iptv.loadProgress,
                prefetchBusy: epgPrefetch.busy,
                guideCovered: epgPrefetch.coveredCount,
                guideTotal: epgPrefetch.targetCount,
                catalogRefreshing: iptv.loading && uiWindow.totalCount > 0,
                hasProviderErrors: !iptv.providerErrors.isEmpty && uiWindow.totalCount > 0
            )
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)

            if guide, uiWindow.totalCount > 0 {
                GuideView(
                    totalCount: uiWindow.totalCount,
                    categoryId: group,
                    preferredChannelId: preferredChannelId,
                    window: guideWindow,
                    prefetchBusy: epgPrefetch.busy,
                    playId: play(id:),
                    onViewport: handleGuideViewport,
                    loadPage: { offset, limit in
                        await iptv.pagedChannelIds(
                            categoryId: group,
                            offset: offset,
                            limit: limit
                        )
                    },
                    onRetryGuide: { Task { await iptv.refreshEPG(force: true) } }
                )
                .equatable()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.bottom, Theme.px(24))
            } else {
                LiveTVChannelGrid(
                    phase: livePhase,
                    channelIds: renderedChannelIds,
                    errorMessage: iptv.error,
                    indexById: channelIndexById,
                    preferredChannelId: preferredChannelId,
                    prefetchBusy: epgPrefetch.busy,
                    onPlay: play(id:),
                    onTileAppear: { index in
                        expandUIWindowIfNeeded(around: index)
                        requestEPGPrefetch(
                            around: index,
                            ahead: 32,
                            behind: 8,
                            limit: 2
                        )
                        prefetchLogos(
                            around: index,
                            ahead: 32,
                            behind: 8,
                            targetSize: CGSize(width: Theme.px(200), height: Theme.px(64))
                        )
                    },
                    onRetry: { Task { await refreshCatalogAndEPG() } },
                    onRetryGuide: { Task { await iptv.refreshEPG(force: true) } }
                )
                .equatable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusSection()
    }
}
