import EnglobeDCore
import IPTVKit
import SwiftUI

/// Chaînes récemment jouées sur cet Apple TV.
enum RecentChannels {
    private static let key = "live.recent"
    private static let limit = 30

    static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func note(_ id: String) {
        UserDefaults.standard.set(Array(([id] + ids.filter { $0 != id }).prefix(limit)), forKey: key)
        UserDefaults.standard.set(id, forKey: ShellStateRestore.lastChannelKey)
    }
}

/// Prefetch EPG hors `@State` de la page — `busy` seul est publié (bandeau), pas chaque slice viewport.
@MainActor
final class LiveEPGPrefetchController: ObservableObject {
    @Published private(set) var busy = false

    private var pending: (ids: [String], limit: Int)?
    private var running = false
    private var lastKey: String?

    func request(ids: [String], limit: Int) {
        guard !ids.isEmpty else { return }
        let key = "\(ids.first ?? "")|\(ids.last ?? "")|\(ids.count)|\(limit)"
        pending = (ids, limit)
        if key == lastKey, running || busy { return }
        lastKey = key
        guard !running else { return }
        Task { await drain() }
    }

    private func drain() async {
        running = true
        busy = true
        defer {
            running = false
            busy = false
        }
        while let next = pending {
            pending = nil
            await IPTVStore.shared.prefetchEPG(for: next.ids, limit: next.limit)
        }
    }
}

/// Viewport guide sans `@State` Set — mute la classe ne reconstruit pas le LazyVStack.
private final class GuideViewportTracker {
    private var visibleIndices: Set<Int> = []
    private var lastRange: (lo: Int, hi: Int)?

    func note(_ index: Int, appearing: Bool) -> (lo: Int, hi: Int, direction: Int)? {
        if appearing {
            visibleIndices.insert(index)
        } else {
            visibleIndices.remove(index)
        }
        guard let lo = visibleIndices.min(), let hi = visibleIndices.max() else {
            lastRange = nil
            return nil
        }
        if lastRange?.lo == lo, lastRange?.hi == hi { return nil }
        let direction = (lastRange.map { lo >= $0.lo } ?? true) ? 1 : -1
        lastRange = (lo, hi)
        return (lo, hi, direction)
    }
}

/// Logo de chaîne (URL absolue), sinon numéro ou initiales.
struct ChannelLogo: View {
    let channel: Item
    /// Taille d’affichage pour downsample ImageIO (évite bitmaps plein écran en grille).
    var targetSize: CGSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous).fill(Theme.gray800)
            if let url = logoURL {
                CachedImage(url: url, targetSize: targetSize) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().padding(Theme.px(6))
                    case .failure, .empty:
                        // Fallback pendant le chargement — évite une tuile vide jusqu’au remount.
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
    }

    private var logoURL: URL? {
        ArtURL.poster(channel, height: 180)
            ?? IPTVLogoURL.resolve(channel.tag("Primary"))
    }

    private var fallback: some View {
        Text(channel.channelNumber ?? String((channel.name ?? "?").prefix(2)))
            .font(Theme.font(Theme.base, .semibold))
            .foregroundStyle(Theme.gray300)
    }
}

// Live TV IPTV (Xtream / M3U) : liste now/next ou guide fenêtré. Sélection confirmée uniquement.

struct LiveTVView: View {
    @ObservedObject private var iptv = IPTVStore.shared
    @ObservedObject private var reachability = NetworkReachability.shared
    @StateObject private var epgPrefetch = LiveEPGPrefetchController()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isShellPlaceActive) private var isActive

    @State private var group = UserDefaults.standard.string(forKey: ShellStateRestore.iptvCategoryKey)
        ?? IPTVCatalogService.allCategoryId
    @State private var guide = UserDefaults.standard.string(forKey: "live.view") == "guide"
    @State private var guideHours = Self.clampedHours(
        UserDefaults.standard.object(forKey: "live.guideHours") as? Int
    )
    @State private var guideDayOffset = 0
    @State private var choice: VersionChoice?
    /// Index O(1) dans `channelIds` — évite `Array(enumerated())` à chaque body.
    @State private var channelIndexById: [String: Int] = [:]
    /// Scope page ; focus chaînes / rail vivent dans leurs enfants (B2).
    @Namespace private var liveScope
    @State private var lastPlayAt: TimeInterval?

    private static let guideHourOptions = [6, 12, 24]

    private var preferredChannelId: String? {
        let last = UserDefaults.standard.string(forKey: ShellStateRestore.lastChannelKey)
            ?? RecentChannels.ids.first
        if let last, channelIndexById[last] != nil { return last }
        return channelIds.first
    }

    private var livePhase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: !channelIds.isEmpty,
            isLoading: iptv.loading && channelIds.isEmpty,
            error: iptv.error
        )
    }

    private var categories: [IPTVCategory] {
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
    private var channelIds: [String] {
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
        .playFlow($choice)
        // Coalescé dans IPTVStore : no-op si déjà chargé (évite double load avec Shell).
        .task(id: isActive) {
            guard isActive else { return }
            await iptv.reload(force: false)
        }
        .task(id: "\(group)|\(isActive)") {
            guard isActive else { return }
            UserDefaults.standard.set(group, forKey: ShellStateRestore.iptvCategoryKey)
            guideDayOffset = 0
            iptv.invalidateZapWorkspace()
            rebuildChannelIndex(iptv.orderedChannelIds(categoryId: group))
            // EPG retenu cross-catégorie : skip si le viewport a déjà assez de programmes.
            await seedEPGPrefetch(onlyIfUnderCovered: true)
        }
        .onChange(of: iptv.catalogRevision) { _, _ in
            // Catalogue seulement — le prefetch EPG ne bump plus cette révision.
            rebuildChannelIndex(iptv.orderedChannelIds(categoryId: group))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .inactive {
                iptv.flushEPGSliceToDisk()
                return
            }
            guard phase == .active, isActive else { return }
            // TTL + visibles/récents uniquement — pas de guide complet.
            Task {
                await iptv.refreshEPG(foregroundResume: true)
                await seedEPGPrefetch()
            }
        }
        .onChange(of: guide) { _, value in
            UserDefaults.standard.set(value ? "guide" : "list", forKey: "live.view")
            // Liste→guide : besoin de plus de programmes ; guide→liste : no-op si déjà couvert.
            Task { await seedEPGPrefetch() }
        }
        .onChange(of: guideHours) { _, value in
            UserDefaults.standard.set(value, forKey: "live.guideHours")
            // Fenêtre horaire : données déjà en cache si couverture guide max — skip seed.
            Task { await seedEPGPrefetch(onlyIfUnderCovered: true) }
        }
        .onChange(of: guideDayOffset) { _, _ in
            Task { await seedEPGPrefetch(onlyIfUnderCovered: true) }
        }
        .refreshable {
            await refreshCatalogAndEPG()
        }
    }

    @ViewBuilder
    private var iptvContent: some View {
        if !iptv.configured {
            Text(L("L’IPTV (Xtream / M3U) : ajoutez un fournisseur dans Réglages → Compte."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .frame(maxWidth: Theme.px(560), alignment: .leading)
                .pagePadding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .focusable()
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
    private var liveTVMainPanel: some View {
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

            LiveTVLoadBanner(
                progress: iptv.loadProgress,
                hasProviderErrors: !iptv.providerErrors.isEmpty && !channelIds.isEmpty
            )
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)

            if guide, !channelIds.isEmpty {
                GuideView(
                    channelIds: channelIds,
                    indexById: channelIndexById,
                    window: guideWindow,
                    playId: play(id:),
                    onViewport: handleGuideViewport
                )
                .equatable()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.bottom, Theme.px(24))
            } else {
                LiveTVChannelGrid(
                    phase: livePhase,
                    channelIds: channelIds,
                    errorMessage: iptv.error,
                    indexById: channelIndexById,
                    preferredChannelId: preferredChannelId,
                    onPlay: play(id:),
                    onTileAppear: { index in
                        requestEPGPrefetch(
                            around: index,
                            ahead: 32,
                            behind: 8,
                            limit: 2
                        )
                        prefetchLogos(around: index, ahead: 32, behind: 8)
                    },
                    onRetry: { Task { await refreshCatalogAndEPG() } }
                )
                .equatable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusSection()
    }

    private var guideWindow: (start: Date, end: Date) {
        guideWindow(at: Date())
    }

    private func guideWindow(at now: Date) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let minute = calendar.component(.minute, from: now)
        let aligned = calendar.date(byAdding: .minute, value: -(minute % 30) - 30, to: now) ?? now
        let start = calendar.date(byAdding: .day, value: guideDayOffset, to: aligned) ?? aligned
        let end = calendar.date(byAdding: .hour, value: guideHours, to: start)
            ?? start.addingTimeInterval(TimeInterval(guideHours) * 3600)
        return (start, end)
    }

    private var guideDayCaption: String {
        let formatter = Self.dayCaptionFormatter
        return formatter.string(from: guideWindow.start)
    }

    private func play(_ channel: Item) {
        let nowTs = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: nowTs)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        RecentChannels.note(channel.id)
        choice = VersionChoice(item: channel, startMs: nil, mode: .straight)
    }

    private func play(id: String) {
        guard let channel = iptv.channel(id: id) else { return }
        let pair = iptv.nowAndNext(for: id, at: Date())
        play(channel.asItem(now: pair.now))
    }

    private func rebuildChannelIndex(_ ids: [String]) {
        var map = [String: Int](minimumCapacity: ids.count)
        for (i, id) in ids.enumerated() { map[id] = i }
        channelIndexById = map
    }

    /// Refresh catalogue (force) puis EPG borné viewport — pas de guide mondial.
    private func refreshCatalogAndEPG() async {
        await iptv.reload(force: true)
        await seedEPGPrefetch()
    }

    /// Prefetch viewport. `onlyIfUnderCovered` : no-op si assez de programmes (changement heures / jour).
    private func seedEPGPrefetch(onlyIfUnderCovered: Bool = false) async {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let limit = guide ? IPTVCatalogService.maxProgrammesPerChannel : 2
        let slice = Array(ids.prefix(guide ? 28 : 48))
        ImageMemoryCache.prefetch(iptv.logoURLs(for: slice))
        if onlyIfUnderCovered, iptv.hasEPGCoverage(for: slice, minProgrammes: limit) {
            return
        }
        epgPrefetch.request(ids: slice, limit: limit)
    }

    private func prefetchLogos(around index: Int, ahead: Int, behind: Int) {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - behind)
        let hi = min(ids.count, index + ahead)
        guard lo < hi else { return }
        ImageMemoryCache.prefetch(iptv.logoURLs(for: Array(ids[lo..<hi])))
    }

    private func handleGuideViewport(first: Int, last: Int, direction: Int) {
        let ahead = direction >= 0 ? 28 : 12
        let behind = direction >= 0 ? 8 : 20
        requestEPGPrefetch(
            around: first,
            endIndex: last,
            ahead: ahead,
            behind: behind,
            limit: IPTVCatalogService.maxProgrammesPerChannel
        )
        prefetchLogos(around: first, ahead: ahead, behind: behind)
    }

    private func requestEPGPrefetch(
        around index: Int,
        endIndex: Int? = nil,
        ahead: Int,
        behind: Int,
        limit: Int
    ) {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - behind)
        let hi = min(ids.count, max(endIndex ?? index, index) + ahead)
        guard lo < hi else { return }
        epgPrefetch.request(ids: Array(ids[lo..<hi]), limit: limit)
    }

    private static func clampedHours(_ raw: Int?) -> Int {
        let value = raw ?? 6
        return guideHourOptions.contains(value) ? value : 6
    }

    private static let dayCaptionFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return formatter
    }()
}

/// Rail vertical catégories — `focusScope` enfant : ↑↓ ne traverse pas le panneau guide/grille.
/// Sélection catégorie = OK uniquement (pas au seul focus).
private struct LiveTVCategoryRail: View {
    let categories: [IPTVCategory]
    @Binding var group: String
    @Namespace private var railScope

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(L("Categories"))
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(Theme.gray400)
                    .padding(.horizontal, Theme.px(14))
                    .padding(.bottom, Theme.px(4))

                ForEach(categories) { category in
                    Button {
                        group = category.id
                    } label: {
                        Text(category.name)
                            .font(Theme.font(Theme.base, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.px(14))
                            .padding(.vertical, Theme.px(12))
                    }
                    .buttonStyle(LiveTVCategoryRowStyle(selected: category.id == group))
                }
            }
            .padding(.vertical, Theme.px(8))
            .padding(.leading, pageInset)
            .padding(.trailing, Theme.px(8))
        }
        .frame(width: Theme.px(240), alignment: .top)
        .frame(maxHeight: .infinity)
        .background(Theme.gray900.opacity(0.35))
        .focusScope(railScope)
        .focusSection()
    }
}

/// Rangée rail — fond blanc au focus, teinte si catégorie active hors focus.
private struct LiveTVCategoryRowStyle: ButtonStyle {
    var selected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, selected: selected)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let selected: Bool

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                        .fill(focused ? Color.white : (selected ? Color.white.opacity(0.12) : Color.clear))
                )
                .scaleEffect(focused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

/// Barre Guide / EPG / Refresh — catégories déplacées dans `LiveTVCategoryRail`.
private struct LiveTVControlsBar: View {
    @Binding var guide: Bool
    @Binding var guideHours: Int
    @Binding var guideDayOffset: Int
    let guideHourOptions: [Int]
    let guideDayCaption: String
    let refreshDisabled: Bool
    let prefetchBusy: Bool
    let onRefresh: () -> Void

    var body: some View {
        HStack(spacing: Theme.px(12)) {
            Button {
                guide.toggle()
            } label: {
                Label(guide ? L("List") : L("Guide"), systemImage: guide ? "list.bullet" : "calendar")
            }
            .buttonStyle(SoftPillStyle(selected: guide))

            if guide {
                // `Group` aplatit dans le HStack (évite un TupleView opaque / spacing cassé).
                // Jour précédent/suivant en icônes : panneau réduit par le rail catégories.
                Group {
                    Menu {
                        ForEach(guideHourOptions, id: \.self) { hours in
                            Button(L("%ld h", hours)) { guideHours = hours }
                        }
                    } label: {
                        Label(L("%ld h", guideHours), systemImage: "clock")
                    }
                    .buttonStyle(SoftPillStyle())

                    Button {
                        guideDayOffset = max(0, guideDayOffset - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(SoftPillStyle())
                    .disabled(guideDayOffset == 0)
                    .accessibilityLabel(L("Previous day"))

                    Button {
                        guideDayOffset += 1
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(L("Next day"))

                    // Empreinte stable : pas de retrait/insertion de vue quand le jour change.
                    Text(guideDayOffset > 0 ? guideDayCaption : " ")
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .opacity(guideDayOffset > 0 ? 1 : 0)
                        .accessibilityHidden(guideDayOffset == 0)
                }
            }

            Spacer(minLength: 0)

            Button(action: onRefresh) {
                Label(L("Refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SoftPillStyle())
            .disabled(refreshDisabled)

            if prefetchBusy {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
}

/// Bandeau chargement / erreurs fournisseurs — isolé du body Live TV.
private struct LiveTVLoadBanner: View {
    let progress: IPTVLoadProgress?
    let hasProviderErrors: Bool

    var body: some View {
        if let progress, progress.total > 0 {
            HStack(spacing: Theme.px(12)) {
                ProgressView()
                Text(
                    L(
                        "Chargement IPTV %ld/%ld%@",
                        progress.finished,
                        progress.total,
                        progress.currentName.map { " · \($0)" } ?? ""
                    )
                )
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                Spacer(minLength: 0)
            }
        } else if hasProviderErrors {
            Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
        }
    }
}

/// Grille 4 colonnes — focus + scope locaux ; `Equatable` skippe le body si le parent invalide (rail ↑↓ / busy).
private struct LiveTVChannelGrid: View, Equatable {
    let phase: ContentPhase
    let channelIds: [String]
    let errorMessage: String?
    let indexById: [String: Int]
    let preferredChannelId: String?
    let onPlay: (String) -> Void
    let onTileAppear: (Int) -> Void
    let onRetry: () -> Void

    @FocusState private var focusedChannelId: String?
    @Namespace private var gridScope

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phase == rhs.phase
            && lhs.channelIds == rhs.channelIds
            && lhs.errorMessage == rhs.errorMessage
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.indexById == rhs.indexById
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.px(16)), count: 4)
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .center, spacing: Theme.px(20)) {
                switch phase {
                case .loading:
                    ForEach(0..<8, id: \.self) { _ in
                        ChannelGridSkeletonCell()
                            .redacted(reason: .placeholder)
                            .opacity(0.55)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                case .error, .offline:
                    ContentStateView(
                        phase: phase,
                        errorMessage: errorMessage,
                        emptyMessage: L("No channels in this group."),
                        onRetry: onRetry
                    ) { EmptyView() }
                    .gridCellColumns(4)
                case .empty:
                    ContentStateView(
                        phase: .empty,
                        emptyMessage: L("No channels in this group."),
                        onRetry: onRetry
                    ) { EmptyView() }
                    .gridCellColumns(4)
                case .content:
                    ForEach(channelIds, id: \.self) { id in
                        ChannelNowTile(channelId: id) {
                            onPlay(id)
                        }
                        .focused($focusedChannelId, equals: id)
                        .prefersDefaultFocus(id == preferredChannelId, in: gridScope)
                        .onAppear {
                            guard let index = indexById[id] else { return }
                            onTileAppear(index)
                        }
                    }
                }
            }
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)
            .padding(.bottom, Theme.px(48))
        }
        .focusScope(gridScope)
        .focusSection()
        .onAppear { restoreFocus() }
        .onChange(of: channelIds) { _, _ in restoreFocus() }
        .onChange(of: preferredChannelId) { _, _ in restoreFocus() }
    }

    private func restoreFocus() {
        focusedChannelId = preferredChannelId ?? channelIds.first
    }
}

/// Squelette d’une tuile grille — même empreinte que `ChannelNowTile` (évite le saut de layout).
private struct ChannelGridSkeletonCell: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .fill(Theme.gray800)
                .frame(maxWidth: .infinity)
                .frame(height: Theme.px(64))
            RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                .fill(Theme.gray800)
                .frame(height: Theme.px(14))
            RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                .fill(Theme.gray800)
                .frame(width: Theme.px(120), height: Theme.px(12))
            Capsule()
                .fill(Theme.gray800)
                .frame(height: Theme.px(3))
        }
        .padding(Theme.px(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                .fill(Theme.gray900.opacity(0.55))
        )
    }
}

/// Tuile compacte — EPG via signal local ; horloge dans une sous-vue (pas autour du Button).
struct ChannelNowTile: View {
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let channelId: String
    let play: () -> Void

    private static let logoSize = CGSize(width: Theme.px(200), height: Theme.px(64))

    var body: some View {
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: Date())
        let item = channel?.asItem(now: pair.now)
        let badge = IPTVStore.shared.providerBadge(for: channelId)
        Button(action: play) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                // Racine unique — nombre de vues constant (skill ForEach / tuile).
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if let item {
                            ChannelLogo(channel: item, targetSize: Self.logoSize)
                        } else {
                            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                                .fill(Theme.gray800)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.logoSize.height)
                    if let badge {
                        IPTVProviderBadge(title: badge)
                    }
                }
                Text(channel?.name ?? "")
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Horloge + barre : invalidation bornée (pas de remount Button / focus).
                ChannelNowTileEPG(channelId: channelId)
            }
            .padding(Theme.px(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                    .fill(Theme.gray900.opacity(0.55))
            )
        }
        .buttonStyle(CardStyle(radius: Theme.px(12)))
        .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
    }
}

/// Programme en cours + progression — `TimelineView` isolé sous la tuile.
/// (L’EPG bump invalide le parent `ChannelNowTile` ; pas de 2ᵉ `@ObservedObject` ici.)
private struct ChannelNowTileEPG: View {
    let channelId: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                Text(pair.now?.title ?? L("Live"))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PlaybackProgressBar(
                    progress: airedShare(
                        from: pair.now?.start,
                        to: pair.now?.end,
                        now: now
                    ) * 100,
                    height: Theme.px(3),
                    capsule: true
                )
            }
        }
    }
}

/// Programme focusé dans le guide (snapshot léger — pas d’objet store publié).
private struct GuideFocusedProgram: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let summary: String?
}

/// Sélection OK cellule → fiche détail (Identifiable pour `fullScreenCover`).
private struct GuideProgramSelection: Identifiable, Hashable {
    var id: String { entry.id }
    let channelId: String
    let channelName: String
    let entry: IPTVEPGEntry
}

/// Pont focus guide → hero : `@Published` lu seulement par le bandeau (pas la grille).
@MainActor
private final class GuideFocusBridge: ObservableObject {
    @Published var channelId: String?
    @Published var program: GuideFocusedProgram?

    func focusChannel(_ id: String) {
        if channelId != id { channelId = id }
        if program != nil { program = nil }
    }

    func focusProgram(channelId: String, entry: IPTVEPGEntry) {
        if self.channelId != channelId { self.channelId = channelId }
        let next = GuideFocusedProgram(
            id: entry.id,
            title: entry.title,
            start: entry.start,
            end: entry.end,
            summary: entry.summary
        )
        if program != next { program = next }
    }
}

/// Guide fenêtré : hero info-only + scroll vertical LazyVStack.
/// Focus bridge : ↑↓ met à jour le bandeau sans reconstruire la grille (`.equatable()` enfant).
struct GuideView: View, Equatable {
    let channelIds: [String]
    let indexById: [String: Int]
    let window: (start: Date, end: Date)
    let playId: (String) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void

    @StateObject private var focusBridge = GuideFocusBridge()
    @State private var programDetail: GuideProgramSelection?
    @State private var playAfterDismiss: String?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.channelIds == rhs.channelIds
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            GuideHeroBanner(focus: focusBridge, fallbackChannelId: channelIds.first)
                .padding(.leading, Theme.px(12))
                .padding(.trailing, pageMargin)

            GuideChannelStack(
                channelIds: channelIds,
                indexById: indexById,
                window: window,
                playId: playId,
                onOpenProgram: { programDetail = $0 },
                onViewport: onViewport,
                focusBridge: focusBridge
            )
            .equatable()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if focusBridge.channelId == nil {
                focusBridge.channelId = channelIds.first
            }
        }
        .onChange(of: channelIds) { _, ids in
            if let current = focusBridge.channelId, ids.contains(current) { return }
            focusBridge.channelId = ids.first
            focusBridge.program = nil
        }
        .fullScreenCover(item: $programDetail, onDismiss: {
            if let id = playAfterDismiss {
                playAfterDismiss = nil
                playId(id)
            }
        }) { detail in
            GuideProgramDetailView(
                detail: detail,
                onPlay: {
                    playAfterDismiss = detail.channelId
                    programDetail = nil
                },
                onClose: { programDetail = nil }
            )
        }
    }
}

/// Bandeau now/next/progress — info seule, **pas** de preview vidéo / 2ᵉ connexion.
/// Si une cellule programme est focusée : titre / horaires / extrait synopsis de cette cellule.
private struct GuideHeroBanner: View {
    @ObservedObject var focus: GuideFocusBridge
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let fallbackChannelId: String?

    private var channelId: String? { focus.channelId ?? fallbackChannelId }
    private static let logoSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let id = channelId
            let channel = id.flatMap { IPTVStore.shared.channel(id: $0) }
            let pair = id.map { IPTVStore.shared.nowAndNext(for: $0, at: now) }
            let focused = focus.program
            let item = channel.map { $0.asItem(now: pair?.now) }
            let programmeTitle: String = {
                if let focused { return focused.title }
                return pair?.now?.title ?? L("Live")
            }()
            let timeCaption: String = {
                if let focused {
                    return Self.timeRange.string(from: focused.start) + " – " + Self.timeRange.string(from: focused.end)
                }
                guard let entry = pair?.now else { return " " }
                return Self.timeRange.string(from: entry.start) + " – " + Self.timeRange.string(from: entry.end)
            }()
            let progressStart = focused?.start ?? pair?.now?.start
            let progressEnd = focused?.end ?? pair?.now?.end
            let showTimes = focused != nil || pair?.now != nil
            let footer: String = {
                if let summary = focused?.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
                    return summary
                }
                if focused != nil { return " " }
                return pair?.next.map { L("Next: %@", $0.title) } ?? " "
            }()
            let footerVisible = focused?.summary?.isEmpty == false
                || (focused == nil && pair?.next != nil)

            HStack(alignment: .center, spacing: Theme.px(20)) {
                ZStack {
                    if let item {
                        ChannelLogo(channel: item, targetSize: Self.logoSize)
                    } else {
                        RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                            .fill(Theme.gray800)
                    }
                }
                .frame(width: Self.logoSize.width, height: Self.logoSize.height)

                VStack(alignment: .leading, spacing: Theme.px(6)) {
                    Text(channel?.name ?? " ")
                        .font(Theme.font(Theme.xl, .semibold))
                        .lineLimit(1)

                    Text(focused == nil ? L("Now: %@", programmeTitle) : programmeTitle)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray200)
                        .lineLimit(1)

                    Text(timeCaption)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .opacity(showTimes ? 1 : 0)

                    PlaybackProgressBar(
                        progress: airedShare(
                            from: progressStart,
                            to: progressEnd,
                            now: now
                        ) * 100,
                        height: Theme.px(4),
                        capsule: true
                    )
                    .frame(maxWidth: Theme.px(420))
                    .opacity(showTimes ? 1 : 0.35)

                    Text(footer)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(2)
                        .opacity(footerVisible ? 1 : 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Theme.px(10))
            .padding(.horizontal, Theme.px(4))
            .frame(maxWidth: .infinity, minHeight: Theme.px(110), alignment: .leading)
            .animation(Motion.ease(Motion.fast), value: id)
            .animation(Motion.ease(Motion.fast), value: focused?.id)
        }
        .accessibilityElement(children: .combine)
    }

    private static let timeRange: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

/// Grille guide isolée — `Equatable` ignore le pont focus (écritures seules depuis les rangées).
/// En-tête timeline épinglé (pane horaires) ; colonne chaînes contrastée à gauche.
/// Largeur = panneau après le rail catégories (pas de `minWidth` fixe qui élargissait le HStack).
private struct GuideChannelStack: View, Equatable {
    let channelIds: [String]
    let indexById: [String: Int]
    let window: (start: Date, end: Date)
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    let focusBridge: GuideFocusBridge

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private let preferredHourWidth = Theme.px(220)

    @State private var viewportTracker = GuideViewportTracker()

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.channelIds == rhs.channelIds
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
    }

    private var windowHours: CGFloat {
        CGFloat(max(window.end.timeIntervalSince(window.start) / 3600, 1))
    }

    var body: some View {
        GeometryReader { geo in
            let hourWidth = hourWidth(for: geo.size.width)
            let totalWidth = hourWidth * windowHours
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(channelIds, id: \.self) { id in
                            GuideChannelRow(
                                channelId: id,
                                window: window,
                                rowHeight: rowHeight,
                                labelWidth: labelWidth,
                                hourWidth: hourWidth,
                                totalWidth: totalWidth,
                                playId: playId,
                                onOpenProgram: onOpenProgram,
                                onFocusChannel: { focusBridge.focusChannel(id) },
                                onFocusProgram: { entry in
                                    focusBridge.focusProgram(channelId: id, entry: entry)
                                }
                            )
                            .onAppear {
                                guard let index = indexById[id] else { return }
                                if let report = viewportTracker.note(index, appearing: true) {
                                    onViewport(report.lo, report.hi, report.direction)
                                }
                            }
                            .onDisappear {
                                guard let index = indexById[id] else { return }
                                if let report = viewportTracker.note(index, appearing: false) {
                                    onViewport(report.lo, report.hi, report.direction)
                                }
                            }
                        }
                    } header: {
                        GuideTimelineHeader(
                            window: window,
                            labelWidth: labelWidth,
                            hourWidth: hourWidth,
                            totalWidth: totalWidth
                        )
                        .background(Theme.gray900.opacity(0.96))
                    }
                }
                .padding(.leading, Theme.px(12))
                .padding(.trailing, pageMargin)
                .padding(.bottom, Theme.px(40))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Heure calée sur la largeur réelle du panneau (après shell + rail catégories).
    /// Si la fenêtre (12/24 h) dépasse, on resserre — jamais de `minWidth` qui déborde.
    private func hourWidth(for containerWidth: CGFloat) -> CGFloat {
        let gutter = Theme.px(8)
        let laneBudget = max(
            Theme.px(64),
            containerWidth - Theme.px(12) - pageMargin - labelWidth - gutter
        )
        if preferredHourWidth * windowHours <= laneBudget {
            return preferredHourWidth
        }
        return laneBudget / windowHours
    }
}

/// En-tête horaires + marqueur « maintenant » via TimelineView (pas de `now` parent).
private struct GuideTimelineHeader: View {
    let window: (start: Date, end: Date)
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat

    private var tickStepHours: Double {
        window.end.timeIntervalSince(window.start) >= 18 * 3600 ? 2 : 1
    }

    private var tickWidth: CGFloat {
        hourWidth * CGFloat(tickStepHours)
    }

    private var hourTicks: [Date] {
        var ticks: [Date] = []
        var cursor = window.start
        let step = tickStepHours * 3600
        while cursor < window.end {
            ticks.append(cursor)
            cursor = cursor.addingTimeInterval(step)
        }
        return ticks
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let nowInWindow = now >= window.start && now <= window.end
            HStack(spacing: 0) {
                // Coin pane chaînes — aligné sur la colonne labels des rangées.
                Color.clear
                    .frame(width: labelWidth, height: Theme.px(32))
                    .padding(.trailing, Theme.px(8))
                    .background(Theme.gray900.opacity(0.55))
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(hourTicks, id: \.self) { tick in
                            Text(Self.timeLabel.string(from: tick))
                                .font(Theme.font(13, .medium))
                                .foregroundStyle(Theme.gray400)
                                .frame(width: tickWidth, alignment: .leading)
                        }
                    }
                    if nowInWindow {
                        nowMarker(at: now)
                    }
                }
                .frame(width: totalWidth, alignment: .leading)
            }
            .padding(.bottom, Theme.px(8))
        }
    }

    private func nowMarker(at now: Date) -> some View {
        let x = CGFloat(now.timeIntervalSince(window.start) / 3600) * hourWidth
        return VStack(spacing: 2) {
            Text(L("Now"))
                .font(Theme.font(11, .semibold))
                .foregroundStyle(Color.red)
                .padding(.horizontal, Theme.px(4))
                .background(Capsule().fill(Color.red.opacity(0.18)))
            Rectangle()
                .fill(Color.red.opacity(0.9))
                .frame(width: 2, height: Theme.px(10))
        }
        .offset(x: max(0, x - Theme.px(18)))
        .allowsHitTesting(false)
    }

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

/// Signale le focus d’un bouton guide vers le bandeau hero (sans FocusState parent).
private struct GuideFocusReporter: ViewModifier {
    @Environment(\.isFocused) private var focused
    let onFocused: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: focused) { _, on in
            if on { onFocused() }
        }
    }
}

/// Rangée guide : EPG via `IPTVEPGSignal` uniquement (pas tout `IPTVStore`).
/// Label OK = lecture ; cellule programme OK = fiche (synopsis) puis Play.
private struct GuideChannelRow: View {
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let channelId: String
    let window: (start: Date, end: Date)
    let rowHeight: CGFloat
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    let onFocusChannel: () -> Void
    let onFocusProgram: (IPTVEPGEntry) -> Void

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let nowInWindow = now >= window.start && now <= window.end
            HStack(alignment: .top, spacing: 0) {
                channelLabel(at: now)
                    .background(Theme.gray900.opacity(0.55))
                ZStack(alignment: .leading) {
                    guideLane(at: now)
                    if nowInWindow {
                        Rectangle()
                            .fill(Color.red.opacity(0.85))
                            .frame(width: 2, height: rowHeight)
                            .offset(x: xOffset(for: now))
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: totalWidth, height: rowHeight)
            }
        }
    }

    @ViewBuilder
    private func channelLabel(at now: Date) -> some View {
        if let channel = IPTVStore.shared.channel(id: channelId) {
            let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
            let item = channel.asItem(now: pair.now)
            Button { playId(channelId) } label: {
                HStack(spacing: Theme.px(10)) {
                    ChannelLogo(
                        channel: item,
                        targetSize: CGSize(width: Theme.px(72), height: Theme.px(40))
                    )
                        .frame(width: Theme.px(72), height: Theme.px(40))
                    VStack(alignment: .leading, spacing: Theme.px(2)) {
                        Text(channel.name)
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(L("Now: %@", pair.now?.title ?? L("Live")))
                            .font(Theme.font(11))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                .frame(width: labelWidth, height: rowHeight, alignment: .leading)
                .padding(.trailing, Theme.px(8))
            }
            .buttonStyle(CardStyle())
            .modifier(GuideFocusReporter(onFocused: onFocusChannel))
        } else {
            Color.clear.frame(width: labelWidth, height: rowHeight)
        }
    }

    @ViewBuilder
    private func guideLane(at now: Date) -> some View {
        let programmes = programmesInWindow
        ZStack(alignment: .leading) {
            Rectangle().fill(Theme.gray900.opacity(0.35))
            if programmes.isEmpty {
                Text(L("No guide for this channel"))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.gray500)
                    .padding(.horizontal, Theme.px(10))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(programmes, id: \.id) { entry in
                    programmeCell(entry, now: now)
                }
            }
        }
        .clipped()
    }

    private var programmesInWindow: [IPTVEPGEntry] {
        IPTVStore.shared.epgEntries(for: channelId).filter { entry in
            entry.end > window.start && entry.start < window.end
        }
    }

    private func programmeCell(_ entry: IPTVEPGEntry, now: Date) -> some View {
        let start = max(entry.start, window.start)
        let end = min(entry.end, window.end)
        let x = xOffset(for: start)
        let width = max(Theme.px(48), CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - Theme.px(4))
        let isLive = entry.isAiring(at: now)
        return Button {
            let name = IPTVStore.shared.channel(id: channelId)?.name ?? ""
            onOpenProgram(
                GuideProgramSelection(channelId: channelId, channelName: name, entry: entry)
            )
        } label: {
            Text(entry.title)
                .font(Theme.font(13, .medium))
                .lineLimit(2)
                .padding(.horizontal, Theme.px(8))
                .frame(width: width, height: rowHeight - Theme.px(8), alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(6), style: .continuous)
                        .fill(isLive ? Theme.brand500.opacity(0.35) : Theme.gray800)
                )
                .overlay(alignment: .topLeading) {
                    if isLive {
                        Text(L("Now"))
                            .font(Theme.font(10, .semibold))
                            .foregroundStyle(Theme.brand500)
                            .padding(.leading, Theme.px(8))
                            .padding(.top, Theme.px(2))
                    }
                }
        }
        .buttonStyle(CardStyle())
        .modifier(GuideFocusReporter(onFocused: { onFocusProgram(entry) }))
        .offset(x: x)
    }

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }
}

/// Fiche programme EPG — synopsis si présent ; Play = zap live (pas de catch-up).
private struct GuideProgramDetailView: View {
    let detail: GuideProgramSelection
    let onPlay: () -> Void
    let onClose: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let entry = detail.entry
            let isLive = entry.isAiring(at: now)
            let synopsis = entry.summary?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let hasSynopsis = !(synopsis ?? "").isEmpty

            ZStack {
                Theme.gray900.ignoresSafeArea()
                VStack(alignment: .leading, spacing: Theme.px(24)) {
                    VStack(alignment: .leading, spacing: Theme.px(10)) {
                        Text(detail.channelName)
                            .font(Theme.font(Theme.sm, .semibold))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)

                        HStack(alignment: .firstTextBaseline, spacing: Theme.px(12)) {
                            Text(entry.title)
                                .font(Theme.font(Theme.xl2, .semibold))
                                .lineLimit(3)
                            if isLive {
                                Text(L("Now"))
                                    .font(Theme.font(Theme.sm, .semibold))
                                    .foregroundStyle(Theme.brand500)
                                    .padding(.horizontal, Theme.px(10))
                                    .padding(.vertical, Theme.px(4))
                                    .background(
                                        Capsule().fill(Theme.brand500.opacity(0.2))
                                    )
                            }
                        }

                        Text(
                            Self.timeRange.string(from: entry.start)
                                + " – "
                                + Self.timeRange.string(from: entry.end)
                        )
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray300)

                        PlaybackProgressBar(
                            progress: airedShare(from: entry.start, to: entry.end, now: now) * 100,
                            height: Theme.px(4),
                            capsule: true
                        )
                        .frame(maxWidth: Theme.px(520))
                        .opacity(isLive ? 1 : 0.25)
                    }

                    ScrollView {
                        Text(
                            hasSynopsis
                                ? (synopsis ?? "")
                                : L("No description for this programme.")
                        )
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(hasSynopsis ? Theme.gray200 : Theme.gray500)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: Theme.px(360))

                    HStack(spacing: Theme.px(20)) {
                        Button(L("Play"), action: onPlay)
                            .buttonStyle(.borderedProminent)
                        Button(L("Back"), action: onClose)
                            .buttonStyle(.bordered)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.px(80))
                .padding(.vertical, Theme.px(60))
                .frame(maxWidth: Theme.px(980), alignment: .leading)
            }
        }
    }

    private static let timeRange: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
