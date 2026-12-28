import EnglobeDCore
import IPTVKit
import SwiftUI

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
        return renderedChannelIds.first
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

    var livePresentationPhase: ContentPhase {
        if !reachability.isOnline && uiWindow.totalCount > 0 { return .offline }
        return livePhase
    }

    private var hasLiveStatusMessages: Bool {
        guard uiWindow.totalCount > 0 else { return false }
        return iptv.loading || !iptv.providerErrors.isEmpty
    }

    private var liveStatusLine: String {
        let channelCount = uiWindow.totalCount > 0 ? uiWindow.totalCount : iptv.channelCount
        let count = max(channelCount, iptv.channelCount)
        let catalogRefreshing = iptv.loading && uiWindow.totalCount > 0
        var parts: [String] = [L("%ld chaînes", count)]
        if let progress = iptv.loadProgress, progress.total > 0, !catalogRefreshing {
            parts.append(L("Chargement IPTV %ld/%ld", progress.finished, progress.total))
        }
        if epgPrefetch.busy, epgPrefetch.targetCount > 0 {
            parts.append(L("guide en cours (%ld/%ld)", epgPrefetch.coveredCount, epgPrefetch.targetCount))
        }
        return parts.joined(separator: " · ")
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

    /// Ids mémoire **uniquement** si `uiWindow.coversAll` (catégorie ≤ softCap).
    /// Hors softCap : utiliser `renderedChannelIds` / `pagedChannelIds` — jamais le catalogue entier.
    func memoryOrderedIdsIfCovered() -> [String] {
        guard uiWindow.coversAll else { return [] }
        _ = iptv.catalogRevision
        return iptv.orderedChannelIds(categoryId: group)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                if !iptv.configured {
                    RefontePageTitle(text: L("Live TV"))
                }
                iptvContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(EnglobedTheme.Design.background)
        .edgeToEdge()
        .focusScope(liveScope)
        .prefersDefaultFocus(true, in: liveScope)
        .playFlow($choice)
        // Catalogue IPTV à la demande : pas de preload shell (Home / Twitch / Stremio).
        // Coalescé dans IPTVStore : no-op si déjà chargé (ex. Recherche → Live TV).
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
                    RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous)
                        .fill(EnglobedTheme.Design.opaqueSurface)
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
        } else {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                LiveTVHeaderBar(
                    statusLine: liveStatusLine,
                    guide: $guide,
                    guideHours: $guideHours,
                    guideDayOffset: $guideDayOffset,
                    guideHourOptions: Self.guideHourOptions,
                    guideDayCaption: guideDayCaption,
                    refreshDisabled: iptv.loading || epgPrefetch.busy,
                    prefetchBusy: epgPrefetch.busy,
                    onRefresh: { Task { await refreshCatalogAndEPG() } }
                )
                LiveTVCategoryRail(categories: categories, group: $group)
                liveTVMainPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Messages + grille / guide — hors rail ; contenu lourd isolé via `.equatable()`.
    @ViewBuilder
    var liveTVMainPanel: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            if hasLiveStatusMessages {
                LiveTVStatusHeader(
                    catalogRefreshing: iptv.loading && uiWindow.totalCount > 0,
                    hasProviderErrors: !iptv.providerErrors.isEmpty && uiWindow.totalCount > 0
                )
            }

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
                .scrollClipDisabled()
            } else {
                LiveTVChannelGrid(
                    phase: livePresentationPhase,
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
                            targetSize: CGSize(
                                width: EnglobedTheme.Design.gridWidth4,
                                height: EnglobedTheme.Design.gridWidth4 * 9 / 16
                            )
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
