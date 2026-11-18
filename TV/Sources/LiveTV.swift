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

/// Logo de chaîne (URL absolue), sinon numéro ou initiales.
struct ChannelLogo: View {
    @EnvironmentObject private var session: Session
    let channel: Item

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous).fill(Theme.gray800)
            if let url = logoURL {
                CachedImage(url: url) { phase in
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
    @EnvironmentObject private var prefs: Preferences
    @ObservedObject private var iptv = IPTVStore.shared
    @ObservedObject private var reachability = NetworkReachability.shared
    @Environment(\.scenePhase) private var scenePhase

    @State private var group = UserDefaults.standard.string(forKey: ShellStateRestore.iptvCategoryKey)
        ?? IPTVCatalogService.allCategoryId
    @State private var guide = UserDefaults.standard.string(forKey: "live.view") == "guide"
    @State private var guideHours = Self.clampedHours(
        UserDefaults.standard.object(forKey: "live.guideHours") as? Int
    )
    @State private var guideDayOffset = 0
    @State private var now = Date()
    @State private var choice: VersionChoice?
    @State private var epgBusy = false
    @State private var prefetchRunning = false
    @State private var pendingPrefetch: (ids: [String], limit: Int)?
    /// Index O(1) dans `channelIds` — évite `Array(enumerated())` à chaque body.
    @State private var channelIndexById: [String: Int] = [:]
    @FocusState private var focusedChannelId: String?
    @Namespace private var liveScope
    @State private var lastPlayAt: TimeInterval?

    private static let guideHourOptions = [6, 12, 24]

    private var preferredChannelId: String? {
        let last = UserDefaults.standard.string(forKey: ShellStateRestore.lastChannelKey)
            ?? RecentChannels.ids.first
        guard let last, channelIds.contains(last) else { return channelIds.first }
        return last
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
        .task { await iptv.reload(force: false) }
        .task(id: group) {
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
            rebuildChannelIndex(iptv.orderedChannelIds(categoryId: group))
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                now = Date()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .inactive {
                iptv.flushEPGSliceToDisk()
                return
            }
            guard phase == .active else { return }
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
        } else if guide && !channelIds.isEmpty {
            VStack(alignment: .leading, spacing: Theme.px(20)) {
                controls
                    .pagePadding()
                loadProgressBanner
                    .pagePadding()
                GuideView(
                    channelIds: channelIds,
                    indexById: channelIndexById,
                    window: guideWindow,
                    now: now,
                    playId: play(id:),
                    onViewport: handleGuideViewport
                )
            }
            .padding(.bottom, Theme.px(24))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            listPage
        }
    }

    @ViewBuilder
    private var loadProgressBanner: some View {
        if let progress = iptv.loadProgress, progress.total > 0 {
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
        } else if !iptv.providerErrors.isEmpty, !channelIds.isEmpty {
            Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
        }
    }

    /// 4 colonnes flexibles (~3–4 tuiles visibles selon la largeur utile Apple TV).
    private var listColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.px(12)), count: 4)
    }

    private var listPage: some View {
        ScrollView {
            // LazyVGrid direct sous ScrollView : virtualisation réelle (pas de VStack parent
            // qui forcerait le layout de toutes les tuiles).
            LazyVGrid(columns: listColumns, alignment: .leading, spacing: Theme.px(12)) {
                Section {
                    if livePhase == .loading {
                        ContentSkeletonGrid(count: 8, style: .channel)
                            .gridCellColumns(4)
                    } else if livePhase == .error || livePhase == .offline || channelIds.isEmpty {
                        ContentStateView(
                            phase: channelIds.isEmpty && iptv.error == nil && reachability.isOnline
                                ? .empty
                                : livePhase,
                            errorMessage: iptv.error,
                            emptyMessage: L("No channels in this group."),
                            onRetry: { Task { await refreshCatalogAndEPG() } }
                        ) { EmptyView() }
                        .gridCellColumns(4)
                    } else {
                        ForEach(channelIds, id: \.self) { id in
                            if let channel = iptv.channel(id: id) {
                                let pair = iptv.nowAndNext(for: id, at: now)
                                let item = channel.asItem(now: pair.now)
                                ChannelNowRow(
                                    channel: item,
                                    nextTitle: pair.next?.title,
                                    now: now
                                ) {
                                    play(item)
                                }
                                .focused($focusedChannelId, equals: id)
                                .prefersDefaultFocus(id == preferredChannelId, in: liveScope)
                                .onAppear {
                                    guard let index = channelIndexById[id] else { return }
                                    requestEPGPrefetch(
                                        around: index,
                                        ahead: 32,
                                        behind: 8,
                                        limit: 2
                                    )
                                    prefetchLogos(around: index, ahead: 32, behind: 8)
                                }
                            }
                        }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: Theme.px(16)) {
                        controls
                        loadProgressBanner
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Theme.px(4))
                }
            }
            .padding(.leading, pageInset)
            .padding(.trailing, pageMargin)
            .padding(.bottom, Theme.px(48))
        }
    }

    private var controls: some View {
        HStack(spacing: Theme.px(12)) {
            Menu {
                ForEach(categories) { category in
                    Button(category.name) { group = category.id }
                }
            } label: {
                Label(categories.first { $0.id == group }?.name ?? L("All channels"), systemImage: "line.3.horizontal.decrease.circle")
            }
            .buttonStyle(SoftPillStyle())

            Button {
                guide.toggle()
            } label: {
                Label(guide ? L("List") : L("Guide"), systemImage: guide ? "list.bullet" : "calendar")
            }
            .buttonStyle(SoftPillStyle(selected: guide))

            if guide {
                Menu {
                    ForEach(Self.guideHourOptions, id: \.self) { hours in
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

                if guideDayOffset > 0 {
                    Text(guideDayCaption)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
            }

            Button {
                Task { await refreshCatalogAndEPG() }
            } label: {
                Label(L("Refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SoftPillStyle())
            .disabled(iptv.loading || epgBusy)

            if epgBusy {
                ProgressView()
            }
            Spacer()
        }
        .focusSection()
    }

    private var guideWindow: (start: Date, end: Date) {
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
        let pair = iptv.nowAndNext(for: id, at: now)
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
        pendingPrefetch = (slice, limit)
        if !prefetchRunning {
            await drainPrefetchQueue()
        }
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
        let slice = Array(ids[lo..<hi])
        pendingPrefetch = (slice, limit)
        guard !prefetchRunning else { return }
        Task { await drainPrefetchQueue() }
    }

    /// Une seule passe réseau à la fois ; garde la dernière demande (backpressure).
    private func drainPrefetchQueue() async {
        prefetchRunning = true
        epgBusy = true
        defer {
            prefetchRunning = false
            epgBusy = false
        }
        while let next = pendingPrefetch {
            pendingPrefetch = nil
            await iptv.prefetchEPG(for: next.ids, limit: next.limit)
        }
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

/// Tuile compacte pour la grille Live TV (4 colonnes) — logo, nom, programme en cours.
struct ChannelNowRow: View {
    let channel: Item
    let nextTitle: String?
    let now: Date
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                ChannelLogo(channel: channel)
                    .frame(maxWidth: .infinity)
                    .frame(height: Theme.px(64))
                Text(channel.name ?? "")
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(1)
                Text(channel.currentProgram?.name ?? L("Live"))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15))
                        Capsule().fill(Theme.brand500)
                            .frame(
                                width: geometry.size.width * airedShare(
                                    from: channel.currentProgram?.starts,
                                    to: channel.currentProgram?.ends,
                                    now: now
                                )
                            )
                    }
                }
                .frame(height: Theme.px(3))
            }
            .padding(Theme.px(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                    .fill(Theme.gray900.opacity(0.55))
            )
        }
        .buttonStyle(CardStyle(radius: Theme.px(12)))
        // nextTitle conservé pour call sites / EPG futur — non affiché (densité grille).
        .accessibilityHint(nextTitle.map { L("Next: %@", $0) } ?? "")
    }
}

/// Guide fenêtré : LazyVStack, EPG O(1) par id au rendu de la rangée visible uniquement.
struct GuideView: View {
    @ObservedObject private var iptv = IPTVStore.shared
    let channelIds: [String]
    let indexById: [String: Int]
    let window: (start: Date, end: Date)
    let now: Date
    let playId: (String) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private var hourWidth: CGFloat { Theme.px(220) }

    @State private var visibleIndices: Set<Int> = []
    @State private var lastReportedLo = 0

    private var totalWidth: CGFloat {
        let hours = window.end.timeIntervalSince(window.start) / 3600
        return hourWidth * CGFloat(max(hours, 1))
    }

    private var nowInWindow: Bool {
        now >= window.start && now <= window.end
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(channelIds, id: \.self) { id in
                        GuideChannelRow(
                            channelId: id,
                            window: window,
                            now: now,
                            nowInWindow: nowInWindow,
                            rowHeight: rowHeight,
                            labelWidth: labelWidth,
                            hourWidth: hourWidth,
                            totalWidth: totalWidth,
                            playId: playId
                        )
                        .onAppear {
                            guard let index = indexById[id] else { return }
                            noteVisible(index, appearing: true)
                        }
                        .onDisappear {
                            guard let index = indexById[id] else { return }
                            noteVisible(index, appearing: false)
                        }
                    }
                } header: {
                    timelineHeader
                        .background(Theme.gray900.opacity(0.96))
                }
            }
            .pagePadding()
            .padding(.bottom, Theme.px(40))
        }
    }

    private var timelineHeader: some View {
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
                    nowMarker
                }
            }
            .frame(width: totalWidth, alignment: .leading)
        }
        .padding(.bottom, Theme.px(8))
    }

    private var tickStepHours: Double {
        window.end.timeIntervalSince(window.start) >= 18 * 3600 ? 2 : 1
    }

    private var tickWidth: CGFloat {
        hourWidth * CGFloat(tickStepHours)
    }

    private var nowMarker: some View {
        let x = xOffset(for: now)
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

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }

    private func noteVisible(_ index: Int, appearing: Bool) {
        if appearing {
            visibleIndices.insert(index)
        } else {
            visibleIndices.remove(index)
        }
        guard let lo = visibleIndices.min(), let hi = visibleIndices.max() else { return }
        let direction = lo >= lastReportedLo ? 1 : -1
        lastReportedLo = lo
        onViewport(lo, hi, direction)
    }

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

/// Rangée guide : lookup O(1) store, pas de copie de catalogue, placeholder si EPG absent.
private struct GuideChannelRow: View {
    @ObservedObject private var iptv = IPTVStore.shared
    let channelId: String
    let window: (start: Date, end: Date)
    let now: Date
    let nowInWindow: Bool
    let rowHeight: CGFloat
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat
    let playId: (String) -> Void

    var body: some View {
        let _ = iptv.catalogRevision
        HStack(alignment: .top, spacing: 0) {
            channelLabel
            ZStack(alignment: .leading) {
                guideLane
                if nowInWindow {
                    nowLine
                }
            }
            .frame(width: totalWidth, height: rowHeight)
        }
    }

    @ViewBuilder
    private var channelLabel: some View {
        if let channel = iptv.channel(id: channelId) {
            let pair = iptv.nowAndNext(for: channelId, at: now)
            let item = channel.asItem(now: pair.now)
            Button { playId(channelId) } label: {
                HStack(spacing: Theme.px(10)) {
                    ChannelLogo(channel: item)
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

    private var nowLine: some View {
        Rectangle()
            .fill(Color.red.opacity(0.85))
            .frame(width: 2, height: rowHeight)
            .offset(x: xOffset(for: now))
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var guideLane: some View {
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
                    programmeCell(entry)
                }
            }
        }
        .clipped()
    }

    /// Filtre local sur la petite liste cachée — pas de rebuild catalogue.
    private var programmesInWindow: [IPTVEPGEntry] {
        iptv.epgEntries(for: channelId).filter { entry in
            entry.end > window.start && entry.start < window.end
        }
    }

    private func programmeCell(_ entry: IPTVEPGEntry) -> some View {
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
