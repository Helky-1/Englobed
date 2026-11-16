import StremioKit
import SwiftUI
import TVServices

// The web app's home as a TV shows it: Continue watching, Next up and each library.

/// What's partway through, then the next episodes, one card a show, most recently watched or aired first,
/// as the web app merges them (lib/jellyfin/queries.ts `mergeRows`).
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

struct HomeView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @State private var resume: [Item] = []
    @State private var nextUp: [Item] = []
    /// Bibliothèque Stremio (cœur / favoris).
    @State private var board: [Item] = []
    /// Episodes of shows you follow airing soon (Jellyfin's Shows/Upcoming), as the web app's row.
    @State private var upcoming: [Item] = []
    @Environment(\.openRoute) private var openRoute
    @Environment(\.openPlace) private var openPlace
    /// Favourite channels, then ones played here lately, with what's on: on a server with Live TV.
    @State private var channels: [Item] = []
    @State private var airing: [String: Item] = [:]
    @State private var libraries: [HomeRow] = []
    @State private var loading = true
    @State private var error: String?
    @State private var choice: VersionChoice?

    var body: some View {
        ScrollView { rows }
            .edgeToEdge()
            .task { if libraries.isEmpty && resume.isEmpty && board.isEmpty { await load() } }
            .refreshOnReturn { await load() }
            .reloadOnWatchChange { await load() }
            .playFlow($choice) { Task { await load() } }
    }

    private var rows: some View {
            LazyVStack(alignment: .leading, spacing: Theme.px(40)) {
                Color.clear.frame(height: Theme.px(16))
                // With "Merge continue watching and next up" on, one row holds both, as the web app's.
                // Stremio : cartes Logo & Artwork comme EngloB Up Next / Continue Watching.
                let merging = prefs.flag("mergeNextUp", false)
                let continuing = merging ? mergeRows(resume, nextUp) : resume
                if !continuing.isEmpty {
                    // Activity is in the rail, so the row needs no button of its own.
                    WideRow(title: L("Continue watching"), items: continuing, seriesArtwork: true, play: play) { EmptyView() }
                }
                if !merging && !nextUp.isEmpty {
                    WideRow(title: L("Next up"), items: nextUp, seriesArtwork: true, play: play) { EmptyView() }
                }
                if !board.isEmpty {
                    ItemRow(row: HomeRow(id: "stremio-library", title: L("Library"), items: board))
                }
                if !channels.isEmpty {
                    LiveRow(channels: channels, airing: airing, play: playChannel) {
                        Button { openPlace(.live) } label: {
                            Label(L("All channels"), systemImage: "play.tv")
                        }
                        .buttonStyle(SoftPillStyle())
                    }
                }
                if !upcoming.isEmpty {
                    // Nothing to play yet, so a card opens its show.
                    WideRow(title: L("Upcoming"), items: upcoming, upcoming: true, play: openShow) { EmptyView() }
                }
                ForEach(libraries) { row in
                    ItemRow(row: row)
                }
                if loading && resume.isEmpty && nextUp.isEmpty && board.isEmpty && libraries.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, Theme.px(200))
                }
                if !loading && resume.isEmpty && nextUp.isEmpty && board.isEmpty && libraries.isEmpty {
                    VStack(spacing: Theme.px(16)) {
                        Text(error ?? L("Nothing here yet. Add catalogs to your configuration."))
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray400)
                        Button(L("Try again")) { Task { await load() } }
                            .buttonStyle(SoftPillStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, Theme.px(200))
                }
            }
            .padding(.bottom, Theme.px(64))
    }

    /// Rangée Accueil Live TV : chaînes récentes IPTV (ou premières du catalogue).
    private func loadIPTVHomeRow() async {
        let limit = 20
        guard IPTVKeychain.isConfigured else {
            channels = []
            airing = [:]
            return
        }
        let store = IPTVStore.shared
        if store.snapshot == nil {
            await store.reload()
        }
        guard let snapshot = store.snapshot else {
            channels = []
            airing = [:]
            return
        }
        let recentIds = RecentChannels.ids
        let byId = Dictionary(uniqueKeysWithValues: snapshot.channels.map { ($0.id, $0) })
        var row = recentIds.compactMap { byId[$0] }
        if row.count < limit {
            for channel in snapshot.channels where row.count < limit && !row.contains(where: { $0.id == channel.id }) {
                row.append(channel)
            }
        }
        let slice = Array(row.prefix(limit))
        channels = slice.map { channel in
            channel.asItem(now: snapshot.nowAndNext(for: channel.id).now)
        }
        airing = Dictionary(uniqueKeysWithValues: channels.compactMap { channel -> (String, Item)? in
            guard let programme = channel.currentProgram else { return nil }
            var item = Item(id: programme.id, name: programme.name, type: "Program")
            item.channelId = channel.id
            item.startDate = programme.startDate
            item.endDate = programme.endDate
            return (channel.id, item)
        })
        if snapshot.kind == .xtream {
            await store.prefetchEPG(for: slice.map(\.id))
            if let updated = store.snapshot {
                channels = slice.map { channel in
                    channel.asItem(now: updated.nowAndNext(for: channel.id).now)
                }
                airing = Dictionary(uniqueKeysWithValues: channels.compactMap { channel -> (String, Item)? in
                    guard let programme = channel.currentProgram else { return nil }
                    var item = Item(id: programme.id, name: programme.name, type: "Program")
                    item.channelId = channel.id
                    item.startDate = programme.startDate
                    item.endDate = programme.endDate
                    return (channel.id, item)
                })
            }
        }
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
        Task { choice = await playChoice(for: item, session: session) }
    }

    private func load() async {
        // Stremio : une rangée par catalogue (hors extras obligatoires et type tv).
        if session.authKey != nil {
            await loadStremio()
            return
        }
        guard let client = session.client, let userId = session.userId else { return }
        loading = true
        error = nil
        defer { loading = false }
        error = L("Connectez-vous à Stremio pour voir vos catalogues.")
    }

    private func loadStremio() async {
        loading = true
        error = nil
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        let addons = session.services.installed
        upcoming = []
        nextUp = []
        await loadIPTVHomeRow()

        guard !addons.isEmpty else {
            error = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            libraries = []
            loading = false
            return
        }

        // Catalogues en parallèle avec la bibliothèque ; rangées affichées dès qu’elles arrivent.
        let catalogsTask = Task { @MainActor in
            var pending: [(order: Int, row: HomeRow)] = []
            for await (order, row) in session.services.catalogs.homeRowsStream(addons: addons) {
                let homeRow = HomeRow(
                    id: row.id,
                    title: "\(row.title) · \(row.addonName)",
                    items: StremioLibraryBridge.decorate(
                        row.metas.map { $0.asItem() },
                        using: session.services.library
                    ),
                    library: nil,
                    catalog: StremioCatalogRef(
                        id: row.id,
                        title: "\(row.title) · \(row.addonName)",
                        baseURL: row.baseURL,
                        catalogType: row.catalogType,
                        catalogID: row.catalogID
                    )
                )
                if let existing = pending.firstIndex(where: { $0.order == order }) {
                    pending[existing] = (order, homeRow)
                } else {
                    pending.append((order, homeRow))
                }
                let sorted = pending.sorted { $0.order < $1.order }.map(\.row)
                if !sameRows(sorted, libraries) { libraries = sorted }
                if loading { loading = false }
            }
            return pending
        }
        defer {
            catalogsTask.cancel()
            loading = false
        }

        _ = try? await session.services.library.pull(force: false)
        // Soigne d’abord les titres/posters (évite les cartes `tt…` sans affiche).
        let boardItems = await StremioLibraryBridge.enrichBoard(
            session.services.library.libraryBoard(),
            session: session
        )
        if boardItems != board { board = boardItems }
        // Affiche d’abord le resume brut, puis enrichit (meta / TMDB) comme EngloB.
        let resumeSeed = session.services.library.continueWatching()
        let resumeQuick = resumeSeed.map(StremioLibraryBridge.asContinueItem)
        if resumeQuick != resume { resume = resumeQuick }
        saveTopShelfStremio(resumeQuick)
        // Badges « vu » si des catalogues sont déjà arrivés avant le pull bibliothèque.
        if !libraries.isEmpty {
            let stamped = libraries.map { row in
                HomeRow(
                    id: row.id,
                    title: row.title,
                    items: StremioLibraryBridge.decorate(row.items, using: session.services.library),
                    library: row.library,
                    catalog: row.catalog,
                    wide: row.wide
                )
            }
            if !sameRows(stamped, libraries) { libraries = stamped }
        }
        // Continue watching / Library visibles tout de suite ; le spinner tombe dès qu’il y a du contenu.
        if !resumeQuick.isEmpty || !boardItems.isEmpty {
            loading = false
        }

        async let enrichedResume = StremioLibraryBridge.enrichContinueItems(resumeSeed, session: session)
        async let nextUpItems = StremioLibraryBridge.buildNextUp(
            library: session.services.library,
            session: session
        )
        let resumeItems = await enrichedResume
        let upNext = await nextUpItems
        if resumeItems != resume { resume = resumeItems }
        if upNext != nextUp { nextUp = upNext }
        saveTopShelfStremio(
            prefs.flag("mergeNextUp", false) ? mergeRows(resumeItems, upNext) : resumeItems,
            nextUp: prefs.flag("mergeNextUp", false) ? [] : upNext
        )

        let pending = await catalogsTask.value
        let finalRows = pending.sorted { $0.order < $1.order }.map(\.row)
        if !sameRows(finalRows, libraries) { libraries = finalRows }
        if finalRows.isEmpty && resumeItems.isEmpty && boardItems.isEmpty && upNext.isEmpty {
            error = L("Nothing here yet. Add catalogs to your configuration.")
        }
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
                    image: ArtURL.seriesArtwork(item, client: nil, height: 540),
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

    /// Continue watching and Next up, for the Apple TV's home screen (Top Shelf).
    private func saveTopShelf(client: JellyfinClient) {
        func entries(_ items: [Item]) -> [TopShelfStore.Entry] {
            items.prefix(12).map { item in
                let title = item.isEpisode
                    ? [item.seriesName, item.episodeCode].compactMap { $0 }.joined(separator: " · ")
                    : item.name ?? ""
                let progress = item.userData?.playedPercentage.map { $0 / 100 }
                return TopShelfStore.Entry(id: item.id, title: title, image: client.still(item, height: 540),
                                           progress: progress.flatMap { $0 > 0 ? $0 : nil })
            }
        }
        let sections: [TopShelfStore.Section] = prefs.flag("mergeNextUp", false)
            ? [.init(title: L("Continue watching"), entries: entries(mergeRows(resume, nextUp)))]
            : [.init(title: L("Continue watching"), entries: entries(resume)), .init(title: L("Next up"), entries: entries(nextUp))]
        TopShelfStore.save(.init(sections: sections))
        TVTopShelfContentProvider.topShelfContentDidChange()
    }

    /// What the web app's Featured on home names (`resume`, `next-up`, `view:<id>`), taking turns;
    /// on Automatic, the Movies and Shows libraries' heads, or the first library's. Only titles with
    /// a backdrop.
    private func homeRows(_ heads: [Int: (Item, [Item])]) -> [HomeRow] {
        heads.keys.sorted().compactMap { key in
            guard let entry = heads[key], !entry.1.isEmpty else { return nil }
            return HomeRow(id: entry.0.id, title: entry.0.name ?? L("Library"), items: entry.1, library: entry.0)
        }
    }

    /// Same rows, titles and titles in the same order, each as it was, its progress and watched
    /// mark included: nothing the screen would show differently.
    private func sameRows(_ a: [HomeRow], _ b: [HomeRow]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { x, y in
            x.id == y.id && x.title == y.title && x.items == y.items
        }
    }
}

/// A title's logo artwork where it has one; its name in large type otherwise.
struct TitleLogo: View {
    @EnvironmentObject private var session: Session
    let item: Item
    let maxHeight: CGFloat
    let maxWidth: CGFloat
    let titleSize: CGFloat

    var body: some View {
        if let url = session.client?.logo(item, width: Int(maxWidth * 2)) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: .leading)
                case .failure:
                    title
                default:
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
        var parts: [AnyView] = []
        if item.isEpisode {
            parts.append(AnyView(Text(item.displayTitle)))
        } else if let year = item.productionYear {
            parts.append(AnyView(Text(String(year))))
        }
        if let score = item.communityRating, score > 0 {
            parts.append(AnyView(HStack(spacing: Theme.px(4)) {
                Image(systemName: "star.fill").foregroundStyle(Theme.star).font(.system(size: Theme.px(12)))
                Text(String(format: "%.1f", score))
            }))
        }
        if let genres = item.genres, !genres.isEmpty {
            parts.append(AnyView(Text(genres.prefix(3).joined(separator: ", "))))
        }
        return MetaLine(parts: parts)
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
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action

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
                    ForEach(items) { item in
                        WideCard(item: item, upcoming: upcoming, seriesArtwork: seriesArtwork) { play(item) }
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

/// A 304 × 171 still with how far it got, its name and time left, and the episode or year under it.
/// Avec `seriesArtwork` : format EngloB Up Next (fond série, logo, chip SxxExx, barre de progression).
struct WideCard: View {
    @Environment(\.cardFocused) private var cardFocused
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @FocusState private var focused: Bool
    let item: Item
    /// Not out yet: the air day over the still, and how long until it beside the name.
    var upcoming = false
    var seriesArtwork = false
    let action: () -> Void

    private var airs: Date? { upcoming ? parseDate(item.premiereDate) : nil }
    /// Spoiler blur: an episode not started, until it has focus.
    private var hidden: Bool { prefs.blurSpoilers && item.unstarted && !focused && !seriesArtwork }

    static let size = CGSize(width: Theme.px(304), height: Theme.px(171))
    /// Un peu plus haut que 16:9 pour laisser la bande logo / chip (EngloB ~0.80 width scale).
    static let seriesSize = CGSize(width: Theme.px(280), height: Theme.px(196))

    private var cardSize: CGSize { seriesArtwork ? Self.seriesSize : Self.size }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    artwork
                        .frame(width: cardSize.width, height: cardSize.height)
                        .blur(radius: hidden ? Theme.px(12) : 0, opaque: true)
                        .animation(.easeOut(duration: 0.3), value: hidden)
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
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(.white.opacity(0.25))
                                Rectangle().fill(Theme.brand500).frame(width: geometry.size.width * progress / 100)
                            }
                        }
                        .frame(height: Theme.px(4))
                    }
                }
                .frame(width: cardSize.width, height: cardSize.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            .focused($focused)
            .onChange(of: focused) { _, on in if on { cardFocused(item) } }
            .itemMenu(item)
            if !seriesArtwork {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.isEpisode ? (item.seriesName ?? "") : (item.name ?? ""))
                            .font(Theme.font(15, .semibold))
                            .lineLimit(1)
                        Spacer(minLength: Theme.px(8))
                        if let until = airs.map(untilLabel) ?? item.timeLeft {
                            Text(until).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400)
                        }
                    }
                    Text(item.isEpisode ? item.displayTitle : item.productionYear.map(String.init) ?? "")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .blur(radius: hidden ? Theme.px(5) : 0)
                        .animation(.easeOut(duration: 0.3), value: hidden)
                }
                .padding(.horizontal, Theme.px(2))
                .frame(width: cardSize.width, alignment: .leading)
            }
        }
    }

    private var artwork: some View {
        RemoteImage(
            url: seriesArtwork
                ? ArtURL.seriesArtwork(item, client: session.client, height: Int(cardSize.height * 2))
                : ArtURL.still(item, client: session.client, height: Int(cardSize.height * 2))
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
                if let logo = ArtURL.logo(item, client: session.client, width: Int(cardSize.width * 1.4)) {
                    AsyncImage(url: logo) { phase in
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
                    if let code = item.episodeCode {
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

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    ZStack {
                        Theme.gray900
                        ChannelLogo(channel: channel)
                            .frame(width: Theme.px(160), height: Theme.px(90))
                    }
                    .frame(width: WideCard.size.width, height: WideCard.size.height)
                    if let programme {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(.white.opacity(0.25))
                                Rectangle().fill(Theme.brand500)
                                    .frame(width: geometry.size.width * airedShare(from: programme.start, to: programme.end, now: Date()))
                            }
                        }
                        .frame(height: Theme.px(4))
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
                .font(Theme.font(15, .semibold))
                Text(programme?.name ?? L("Live"))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(1)
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: WideCard.size.width, alignment: .leading)
        }
    }
}

/// Told which card has focus.
private struct CardFocusedKey: EnvironmentKey {
    static let defaultValue: (Item) -> Void = { _ in }
}

extension EnvironmentValues {
    var cardFocused: (Item) -> Void {
        get { self[CardFocusedKey.self] }
        set { self[CardFocusedKey.self] = newValue }
    }
}
