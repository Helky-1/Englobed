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
    @FocusState private var focusedChannelId: String?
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
            if Task.isCancelled { return }
            focusedChannelId = preferredChannelId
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
            // Barre d’outils hors ScrollView / LazyVGrid : même `pagePadding` en liste et
            // en guide — évite le saut horizontal au toggle EPG (header de Section ≠ pagePadding).
            VStack(alignment: .leading, spacing: Theme.px(20)) {
                LiveTVControlsBar(
                    categories: categories,
                    group: $group,
                    guide: $guide,
                    guideHours: $guideHours,
                    guideDayOffset: $guideDayOffset,
                    guideHourOptions: Self.guideHourOptions,
                    guideDayCaption: guideDayCaption,
                    refreshDisabled: iptv.loading || epgPrefetch.busy,
                    prefetchBusy: epgPrefetch.busy,
                    onRefresh: { Task { await refreshCatalogAndEPG() } }
                )
                .pagePadding()
                LiveTVLoadBanner(
                    progress: iptv.loadProgress,
                    hasProviderErrors: !iptv.providerErrors.isEmpty && !channelIds.isEmpty
                )
                .pagePadding()
                if guide, !channelIds.isEmpty {
                    GuideView(
                        channelIds: channelIds,
                        indexById: channelIndexById,
                        window: guideWindow,
                        playId: play(id:),
                        onViewport: handleGuideViewport
                    )
                    .padding(.bottom, Theme.px(24))
                } else {
                    LiveTVChannelGrid(
                        phase: livePhase,
                        channelIds: channelIds,
                        errorMessage: iptv.error,
                        indexById: channelIndexById,
                        preferredChannelId: preferredChannelId,
                        liveScope: liveScope,
                        focusedChannelId: $focusedChannelId,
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
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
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
        focusedChannelId = channel.id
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

/// Barre catégorie / Guide / EPG — inputs étroits (pas tout `IPTVStore`).
private struct LiveTVControlsBar: View {
    let categories: [IPTVCategory]
    @Binding var group: String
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
            Menu {
                ForEach(categories) { category in
                    Button(category.name) { group = category.id }
                }
            } label: {
                Label(
                    categories.first { $0.id == group }?.name ?? L("All channels"),
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            }
            .buttonStyle(SoftPillStyle())

            Button {
                guide.toggle()
            } label: {
                Label(guide ? L("List") : L("Guide"), systemImage: guide ? "list.bullet" : "calendar")
            }
            .buttonStyle(SoftPillStyle(selected: guide))

            if guide {
                // `Group` aplatit dans le HStack (évite un TupleView opaque / spacing cassé).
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
                        Label(L("Previous day"), systemImage: "chevron.left")
                    }
                    .buttonStyle(SoftPillStyle())
                    .disabled(guideDayOffset == 0)

                    Button {
                        guideDayOffset += 1
                    } label: {
                        Label(L("Next day"), systemImage: "chevron.right")
                    }
                    .buttonStyle(SoftPillStyle())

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

/// Grille 4 colonnes — LazyVGrid direct sous ScrollView (virtualisation).
private struct LiveTVChannelGrid: View {
    let phase: ContentPhase
    let channelIds: [String]
    let errorMessage: String?
    let indexById: [String: Int]
    let preferredChannelId: String?
    let liveScope: Namespace.ID
    @FocusState.Binding var focusedChannelId: String?
    let onPlay: (String) -> Void
    let onTileAppear: (Int) -> Void
    let onRetry: () -> Void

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
                        .prefersDefaultFocus(id == preferredChannelId, in: liveScope)
                        .onAppear {
                            guard let index = indexById[id] else { return }
                            onTileAppear(index)
                        }
                    }
                }
            }
            .padding(.leading, pageInset)
            .padding(.trailing, pageMargin)
            .padding(.bottom, Theme.px(48))
        }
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
        Button(action: play) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                // Racine unique — nombre de vues constant (skill ForEach / tuile).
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

/// Guide fenêtré : scroll **vertical** + LazyVStack ; piste horaire large dans chaque rangée.
/// Pas d’`@ObservedObject` store ici — seules les rangées écoutent `IPTVEPGSignal`.
struct GuideView: View {
    let channelIds: [String]
    let indexById: [String: Int]
    let window: (start: Date, end: Date)
    let playId: (String) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private var hourWidth: CGFloat { Theme.px(220) }

    /// Classe `@State` : mute sans invalider le body.
    @State private var viewportTracker = GuideViewportTracker()

    private var totalWidth: CGFloat {
        let hours = window.end.timeIntervalSince(window.start) / 3600
        return hourWidth * CGFloat(max(hours, 1))
    }

    var body: some View {
        // Vertical seul → LazyVStack virtualise vraiment.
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
                            playId: playId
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
            .pagePadding()
            .padding(.bottom, Theme.px(40))
            .frame(minWidth: labelWidth + totalWidth, alignment: .leading)
        }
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
                Color.clear.frame(width: labelWidth, height: Theme.px(32))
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

/// Rangée guide : EPG via `IPTVEPGSignal` uniquement (pas tout `IPTVStore`).
private struct GuideChannelRow: View {
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let channelId: String
    let window: (start: Date, end: Date)
    let rowHeight: CGFloat
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat
    let playId: (String) -> Void

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let nowInWindow = now >= window.start && now <= window.end
            HStack(alignment: .top, spacing: 0) {
                channelLabel(at: now)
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
        return Button { playId(channelId) } label: {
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
        .offset(x: x)
    }

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }
}
