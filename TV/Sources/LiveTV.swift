import EnglobeDCore
import IPTVKit
import os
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

/// Prefetch EPG hors `@State` de la page — `busy` + couverture viewport (bandeau), pas chaque slice.
@MainActor
final class LiveEPGPrefetchController: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var coveredCount = 0
    @Published private(set) var targetCount = 0

    private var pending: (ids: [String], limit: Int)?
    private var running = false
    private var lastKey: String?
    /// Latence tuile → premier programme (tranche visible). Une fois par session Live.
    private var firstProgrammeSignpost: OSSignpostIntervalState?
    private var firstProgrammeStartedAt: Date?
    private var firstProgrammeLogged = false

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
            targetCount = next.ids.count
            await IPTVStore.shared.prefetchEPG(for: next.ids, limit: next.limit)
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
        .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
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
    @ObservedObject private var iptv = IPTVStore.shared
    @ObservedObject private var reachability = NetworkReachability.shared
    @StateObject private var epgPrefetch = LiveEPGPrefetchController()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.displayScale) private var displayScale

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
    /// Logos hors écran. Annulé quand Live TV n’est plus l’onglet visible.
    @State private var logoPrefetchTask: Task<Void, Never>?
    @State private var pairingIPTV = false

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
        .onChange(of: isActive) { _, active in
            if !active { cancelLogoPrefetch() }
        }
        .onDisappear { cancelLogoPrefetch() }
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
    private var iptvContent: some View {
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

            LiveTVStatusHeader(
                channelCount: channelIds.isEmpty ? iptv.channelCount : channelIds.count,
                allChannelsCount: iptv.channelCount,
                progress: iptv.loadProgress,
                prefetchBusy: epgPrefetch.busy,
                guideCovered: epgPrefetch.coveredCount,
                guideTotal: epgPrefetch.targetCount,
                catalogRefreshing: iptv.loading && !channelIds.isEmpty,
                hasProviderErrors: !iptv.providerErrors.isEmpty && !channelIds.isEmpty
            )
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)

            if guide, !channelIds.isEmpty {
                GuideView(
                    channelIds: channelIds,
                    indexById: channelIndexById,
                    window: guideWindow,
                    prefetchBusy: epgPrefetch.busy,
                    playId: play(id:),
                    onViewport: handleGuideViewport,
                    onRetryGuide: { Task { await iptv.refreshEPG(force: true) } }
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
                    prefetchBusy: epgPrefetch.busy,
                    onPlay: play(id:),
                    onTileAppear: { index in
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
        let budget = guide ? 28 : 48
        let logoSlice = Array(ids.prefix(budget))
        // Budget EPG réservé aux chaînes réelles (pas les bannières « ▬▬ FRANCE ▬▬ »).
        let epgSlice = nonSeparatorChannelIds(from: ids, budget: budget)
        let logoSide = guide
            ? CGSize(width: Theme.px(72), height: Theme.px(40))
            : CGSize(width: Theme.px(200), height: Theme.px(64))
        scheduleLogoPrefetch(iptv.logoURLs(for: logoSlice), targetSize: logoSide)
        guard !epgSlice.isEmpty else { return }
        if onlyIfUnderCovered, iptv.hasEPGCoverage(for: epgSlice, minProgrammes: limit) {
            return
        }
        epgPrefetch.request(ids: epgSlice, limit: limit)
    }

    private func prefetchLogos(around index: Int, ahead: Int, behind: Int, targetSize: CGSize) {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - behind)
        let hi = min(ids.count, index + ahead)
        guard lo < hi else { return }
        scheduleLogoPrefetch(iptv.logoURLs(for: Array(ids[lo..<hi])), targetSize: targetSize)
    }

    private func scheduleLogoPrefetch(_ urls: [URL], targetSize: CGSize) {
        guard isActive else { return }
        logoPrefetchTask?.cancel()
        let pixels = ImageMemoryCache.maxPixelSize(for: targetSize, scale: displayScale)
        let task = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
        logoPrefetchTask = task
        if !isActive {
            task.cancel()
            logoPrefetchTask = nil
        }
    }

    private func cancelLogoPrefetch() {
        logoPrefetchTask?.cancel()
        logoPrefetchTask = nil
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
        prefetchLogos(
            around: first,
            ahead: ahead,
            behind: behind,
            targetSize: CGSize(width: Theme.px(72), height: Theme.px(40))
        )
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
        let target = hi - lo
        var slice = Array(ids[lo..<hi]).filter { !isSeparatorChannelId($0) }
        var cursor = hi
        while slice.count < target, cursor < ids.count {
            let id = ids[cursor]
            cursor += 1
            if !isSeparatorChannelId(id) {
                slice.append(id)
            }
        }
        guard !slice.isEmpty else { return }
        epgPrefetch.request(ids: slice, limit: limit)
    }

    /// Parcourt `ids` dans l’ordre fournisseur ; saute les séparateurs jusqu’au budget.
    private func nonSeparatorChannelIds(from ids: [String], budget: Int) -> [String] {
        guard budget > 0 else { return [] }
        var out: [String] = []
        out.reserveCapacity(min(budget, ids.count))
        for id in ids {
            if out.count >= budget { break }
            if isSeparatorChannelId(id) { continue }
            out.append(id)
        }
        return out
    }

    private func isSeparatorChannelId(_ id: String) -> Bool {
        guard let name = iptv.channel(id: id)?.name else { return false }
        return IPTVChannelNameNormalizer.isSeparatorChannelName(name)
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

/// En-tête statut catalogue / guide — pas de spinner plein écran si le disque est déjà affiché.
private struct LiveTVStatusHeader: View {
    let channelCount: Int
    let allChannelsCount: Int
    let progress: IPTVLoadProgress?
    let prefetchBusy: Bool
    let guideCovered: Int
    let guideTotal: Int
    let catalogRefreshing: Bool
    let hasProviderErrors: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            HStack(spacing: Theme.px(12)) {
                Text(statusLine)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)
                if catalogRefreshing {
                    Text(L("Mise à jour…"))
                        .font(Theme.font(Theme.xs, .semibold))
                        .foregroundStyle(Theme.gray200)
                        .padding(.horizontal, Theme.px(10))
                        .padding(.vertical, Theme.px(4))
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                Spacer(minLength: 0)
            }
            if hasProviderErrors {
                Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var statusLine: String {
        let count = max(channelCount, allChannelsCount)
        var parts: [String] = [L("%ld chaînes", count)]
        if let progress, progress.total > 0, !catalogRefreshing {
            parts.append(L("Chargement IPTV %ld/%ld", progress.finished, progress.total))
        }
        if prefetchBusy, guideTotal > 0 {
            parts.append(L("guide en cours (%ld/%ld)", guideCovered, guideTotal))
        }
        return parts.joined(separator: " · ")
    }
}

/// Carte centrée quand aucun fournisseur IPTV n’est configuré.
private struct LiveTVEmptyProviderCard: View {
    let onAdd: () -> Void
    @Namespace private var scope
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(spacing: Theme.px(20)) {
            Image(systemName: "tv.badge.plus")
                .font(.system(size: Theme.px(48), weight: .medium))
                .foregroundStyle(Theme.gray300)
            Text(L("Ajoutez votre fournisseur IPTV"))
                .font(Theme.font(Theme.xl, .semibold))
                .multilineTextAlignment(.center)
            Text(L("Scannez un QR depuis Réglages → IPTV pour connecter Xtream ou une playlist M3U. Les chaînes apparaîtront ici."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(520))
            Button(L("Ajouter un fournisseur"), action: onAdd)
                .buttonStyle(PrimaryPillStyle())
                .focused($addFocused)
                .prefersDefaultFocus(true, in: scope)
        }
        .padding(Theme.px(40))
        .frame(maxWidth: Theme.px(640))
        .background(
            RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                .fill(Theme.gray900.opacity(0.85))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
        .onAppear { addFocused = true }
    }
}

/// Grille 4 colonnes — focus + scope locaux ; `Equatable` skippe le body si le parent invalide (rail ↑↓ / busy).
private struct LiveTVChannelGrid: View, Equatable {
    let phase: ContentPhase
    let channelIds: [String]
    let errorMessage: String?
    let indexById: [String: Int]
    let preferredChannelId: String?
    let prefetchBusy: Bool
    let onPlay: (String) -> Void
    let onTileAppear: (Int) -> Void
    let onRetry: () -> Void
    let onRetryGuide: () -> Void

    @FocusState private var focusedChannelId: String?
    @Namespace private var gridScope

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phase == rhs.phase
            && lhs.channelIds == rhs.channelIds
            && lhs.errorMessage == rhs.errorMessage
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.indexById == rhs.indexById
            && lhs.prefetchBusy == rhs.prefetchBusy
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
                        ChannelNowTile(
                            channelId: id,
                            prefetchBusy: prefetchBusy,
                            onRetryGuide: onRetryGuide
                        ) {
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
    var prefetchBusy: Bool = false
    var onRetryGuide: (() -> Void)? = nil
    let play: () -> Void

    private static let logoSize = CGSize(width: Theme.px(200), height: Theme.px(64))

    var body: some View {
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: Date())
        let item = channel?.asItem(now: pair.now)
        let badge = IPTVStore.shared.providerBadge(for: channelId)
        let remaining = pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: Date()) }
        Button(action: play) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if let item {
                            ChannelLogo(channel: item, targetSize: Self.logoSize)
                        } else {
                            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                                .fill(Theme.gray800)
                                .frame(width: Self.logoSize.width, height: Self.logoSize.height)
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
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ChannelNowTileEPG(
                    channelId: channelId,
                    prefetchBusy: prefetchBusy,
                    onRetryGuide: onRetryGuide
                )
            }
            .padding(Theme.px(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                    .fill(Theme.gray900.opacity(0.55))
            )
        }
        .buttonStyle(CardStyle(radius: Theme.px(12)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(channelAccessibilityLabel(
            number: item?.channelNumber,
            name: channel?.name,
            programme: pair.now?.title,
            remainingMinutes: remaining
        ))
        .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
    }
}

private func channelAccessibilityLabel(
    number: String?,
    name: String?,
    programme: String?,
    remainingMinutes: Int?
) -> String {
    var parts: [String] = []
    if let number { parts.append(L("Chaîne %@", number)) }
    if let name, !name.isEmpty { parts.append(name) }
    if let programme, !programme.isEmpty { parts.append(programme) }
    if let remainingMinutes, remainingMinutes > 0 {
        parts.append(L("reste %ld minutes", remainingMinutes))
    }
    return parts.joined(separator: ", ")
}

/// Programme en cours + progression — `TimelineView` isolé sous la tuile.
private struct ChannelNowTileEPG: View {
    let channelId: String
    let prefetchBusy: Bool
    var onRetryGuide: (() -> Void)? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let state = IPTVStore.shared.epgRowState(
                for: channelId,
                minProgrammes: 1,
                isPrefetching: prefetchBusy,
                now: now
            )
            EPGRowStatusView(state: state, nowChannelId: channelId, at: now, onRetry: onRetryGuide)
        }
    }
}

/// Rendu des 3 états guide (squelette / message / programme).
struct EPGRowStatusView: View {
    let state: EPGRowState
    var nowChannelId: String? = nil
    var at: Date = Date()
    var onRetry: (() -> Void)? = nil

    var body: some View {
        switch state {
        case .loading:
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                    .fill(Theme.gray800)
                    .frame(height: Theme.px(14))
                RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                    .fill(Theme.gray800)
                    .frame(width: Theme.px(120), height: Theme.px(12))
            }
            .accessibilityLabel(L("Chargement du guide"))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .unavailable(.downloadFailed(let minutes)):
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                if let onRetry {
                    Button(L("Réessayer"), action: onRetry)
                        .buttonStyle(SoftPillStyle())
                }
            }
        case .loaded:
            if let id = nowChannelId {
                let pair = IPTVStore.shared.nowAndNext(for: id, at: at)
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
                            now: at
                        ) * 100,
                        height: Theme.px(3),
                        capsule: true
                    )
                }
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
    var prefetchBusy: Bool = false
    let playId: (String) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)? = nil

    @StateObject private var focusBridge = GuideFocusBridge()
    @State private var programDetail: GuideProgramSelection?
    @State private var playAfterDismiss: String?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.channelIds == rhs.channelIds
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
            && lhs.prefetchBusy == rhs.prefetchBusy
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
                prefetchBusy: prefetchBusy,
                playId: playId,
                onOpenProgram: { programDetail = $0 },
                onViewport: onViewport,
                onRetryGuide: onRetryGuide,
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
    let prefetchBusy: Bool
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)? = nil
    let focusBridge: GuideFocusBridge

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private let preferredHourWidth = Theme.px(220)

    @State private var viewportTracker = GuideViewportTracker()

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.channelIds == rhs.channelIds
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
            && lhs.prefetchBusy == rhs.prefetchBusy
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
                                prefetchBusy: prefetchBusy,
                                playId: playId,
                                onOpenProgram: onOpenProgram,
                                onRetryGuide: onRetryGuide,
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
                                .font(Theme.font(Theme.xs, .medium))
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
                .font(Theme.font(Theme.xs, .semibold))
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
    var prefetchBusy: Bool = false
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    var onRetryGuide: (() -> Void)? = nil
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
                            .font(Theme.font(Theme.xs))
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
        let state = IPTVStore.shared.epgRowState(
            for: channelId,
            minProgrammes: 1,
            isPrefetching: prefetchBusy,
            now: now
        )
        ZStack(alignment: .leading) {
            Rectangle().fill(Theme.gray900.opacity(0.35))
            if programmes.isEmpty {
                EPGRowStatusView(
                    state: state == .loaded ? .unavailable(.noMatch) : state,
                    onRetry: onRetryGuide
                )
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
                .font(Theme.font(Theme.xs, .medium))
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
                            .font(Theme.font(Theme.xs, .semibold))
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
                            .foregroundStyle(hasSynopsis ? Theme.gray200 : Theme.gray400)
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

#if DEBUG
#Preview("Guide — chargement") {
    EPGRowStatusView(state: .loading)
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Guide — sans guide") {
    EPGRowStatusView(state: .unavailable(.noMatch))
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Guide — échec") {
    EPGRowStatusView(state: .unavailable(.downloadFailed(retryInMinutes: 5)), onRetry: {})
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Sans fournisseur") {
    LiveTVEmptyProviderCard(onAdd: {})
        .background(Theme.background)
}
#endif
