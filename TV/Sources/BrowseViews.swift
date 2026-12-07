import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit

/// Destination navigation : fiche titre ou grille catalogue Stremio.
enum Route: Hashable {
    case item(Item)
    case catalog(StremioCatalogRef)
}

/// After an episode ends, the series page focuses the next episode card once.
@MainActor
enum DetailArrival {
    static var focusNextEpisode = false
}

/// Référence catalogue addon pour « Voir tout » + pagination `skip`.
struct StremioCatalogRef: Hashable, Identifiable {
    var id: String
    var title: String
    var baseURL: String
    var catalogType: String
    var catalogID: String

    /// Catalogues Stremio `type: tv` (Live Now, etc.) : cartes paysage comme Stremio TV.
    var usesWidePosters: Bool {
        catalogType.caseInsensitiveCompare("tv") == .orderedSame
    }
}

extension View {
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            Group {
                switch route {
                case .item(let item): DetailView(item: item)
                case .catalog(let catalog): CatalogBrowseView(catalog: catalog)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

/// Beside the docked rail a page starts flush against it, with 40 px on the far side.
let pageMargin = Theme.px(40)

/// Room beside the rail for a focused card's ring, drawn just outside the card.
let pageInset = Theme.px(8)

extension View {
    /// A page's edges: 8 px off the rail, which a focused card's ring needs, and 40 px on the far side.
    func pagePadding() -> some View { padding(.leading, pageInset).padding(.trailing, pageMargin) }

    /// The web app draws a TV's pages edge to edge. A scroll view otherwise insets its content
    /// by tvOS's TV-safe margins, even inside a screen that ignores them.
    func edgeToEdge() -> some View {
        scrollClipDisabled().ignoresSafeArea()
    }
}

/// A page's heading, as the web app's are.
struct PageTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.font(Theme.xl3, .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .pagePadding()
            .padding(.top, Theme.px(40))
    }
}

// MARK: - Home

struct HomeRow: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [Item]
    var catalog: StremioCatalogRef?
    /// Stills rather than posters: what's under way.
    var wide = false
}

/// Rangée catalogue — `Equatable` + `.equatable()` pour skipper le body si seule une autre rangée change.
struct ItemRow: View, Equatable {
    let row: HomeRow

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row
    }

    /// Index O(1) hors cellules — évite `ForEach(Array(enumerated()))`.
    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: row.items.count)
        for (index, item) in row.items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        let indexById = itemIndexById
        return VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(row.title)
                .font(Theme.font(Theme.xl, .semibold))
                .pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(row.items) { item in
                        // Preview 16:9 élargit le slot du rail (décale les voisines). Pas en grille.
                        // Pas de railAppear ici : concurrence focus / scroll Home avec beaucoup d’addons.
                        PosterLink(item: item, wide: row.wide, previews: !row.wide)
                            .onAppear {
                                PosterPrefetch.near(
                                    items: row.items,
                                    around: indexById[item.id] ?? 0,
                                    wide: row.wide
                                )
                            }
                    }
                    if let catalog = row.catalog {
                        SeeAllCatalogCard(catalog: catalog, wide: row.wide)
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

struct SeeAllCatalogCard: View {
    let catalog: StremioCatalogRef
    var wide = false

    private var size: CGSize {
        wide ? WideCard.size : CGSize(width: Theme.px(168), height: Theme.px(252))
    }

    var body: some View {
        NavigationLink(value: Route.catalog(catalog)) {
            SeeAllFace(name: catalog.title)
                .frame(width: size.width, height: size.height)
        }
        .buttonStyle(CardStyle())
    }
}

private struct SeeAllFace: View {
    @Environment(\.isFocused) private var focused
    let name: String

    var body: some View {
        VStack(spacing: Theme.px(12)) {
            ZStack {
                Circle().fill(focused ? Color.white : Color.white.opacity(0.1))
                Image(systemName: "arrow.right")
                    .font(Theme.symbol(18, weight: .semibold)
                    .foregroundStyle(focused ? Color.black : Color.white)
            }
            .frame(width: Theme.px(48), height: Theme.px(48))
            VStack(spacing: Theme.px(2)) {
                Text(L("See all")).font(Theme.font(Theme.sm, .semibold))
                Text(name)
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Theme.px(12))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .fill(Color.white.opacity(focused ? 0.08 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: Theme.px(1))
        )
    }
}

struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Theme.px(6)) {
            configuration.title
            configuration.icon.font(Theme.symbol(12, weight: .semibold)
        }
    }
}

/// A title's poster, 168 × 252, with its name and year under it, as the web app's TV rows show;
/// with `wide`, a still instead.
struct PosterLink: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.performanceProfile) private var performance
    @FocusState private var focused: Bool
    let item: Item
    var wide: Bool = false
    /// Opens into a card preview when focus rests on it (Settings > Interface > Card previews).
    var previews = false
    @State private var opened = false

    /// A poster's width at the web app's Poster size: small, medium or large.
    static func width(_ size: String) -> CGFloat {
        Theme.px(size == "small" ? 136 : size == "large" ? 200 : 168)
    }

    private var stillWide: Bool { wide || item.isEpisode }
    private var posterSize: CGSize {
        let width = Self.width(chrome.posterSize)
        return stillWide ? WideCard.size : CGSize(width: width, height: width * 1.5)
    }
    /// Preview 16:9 — même hauteur que le poster, largeur élargie pour pousser le rail.
    private var previewSize: CGSize {
        CGSize(width: posterSize.height * 16 / 9, height: posterSize.height)
    }
    private var layoutSize: CGSize {
        opened ? previewSize : posterSize
    }

    /// Movies, shows and episodes preview; a collection's card already shows all it has.
    /// Désactivé en thermal `.serious` / `.critical` (pas de trailer auto).
    private var previewable: Bool {
        previews
            && chrome.cardPreviews
            && performance.cardPreviews
            && (item.type == "Movie" || item.isSeries || item.isEpisode)
    }

    private var imageURL: URL? {
        stillWide
            ? ArtURL.still(item, height: Int(posterSize.height * 2))
            : ArtURL.poster(item, height: Int(posterSize.height * 2))
    }

    /// Série commencée mais pas entièrement vue (vs checkmark = terminée).
    private var seriesInProgress: Bool {
        guard item.isSeries, item.userData?.played != true else { return false }
        if let left = item.userData?.unplayedItemCount, left > 0 { return true }
        if let pct = item.userData?.playedPercentage, pct > 0 { return true }
        return item.userData?.lastPlayedDate != nil
    }

    private var previewAnimation: Animation {
        Motion.cardPreview(reduceMotion: reduceMotion)
    }

    /// Insertion douce (scale léger) ; fermeture en fondu seul — pas de bounce.
    private var previewTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .leading)),
                removal: .opacity
              )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            NavigationLink(value: Route.item(item)) {
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topTrailing) {
                        RemoteImage(url: imageURL, targetSize: posterSize)
                            .frame(width: posterSize.width, height: posterSize.height)
                        cardBadges
                            .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottom) {
                        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
                            PlaybackProgressBar(progress: progress)
                        }
                    }
                    .frame(width: posterSize.width, height: posterSize.height)
                    .opacity(opened ? 0 : 1)

                    if opened {
                        CardPreview(item: item, size: previewSize)
                            .frame(width: previewSize.width, height: previewSize.height)
                            .transition(previewTransition)
                    }
                }
                .frame(width: layoutSize.width, height: layoutSize.height, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            .focused($focused)
            .onChange(of: focused) { _, on in
                if on { cardFocused(item) }
                if !on {
                    withAnimation(previewAnimation) { opened = false }
                }
            }
            // Focus resting on it opens it out, as the web app's TV layout does.
            .task(id: focused) {
                guard focused, previewable else { return }
                try? await Task.sleep(for: CardPreviewTiming.rest)
                guard !Task.isCancelled, focused, PerformanceRuntime.profile.cardPreviews else { return }
                withAnimation(previewAnimation) { opened = true }
            }
            .itemMenu(item)
            // What the web app's Poster text asks for: the title, the year, both or neither.
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                if posterLines.contains("title") {
                    Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
                        .font(Theme.font(Theme.sm, .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                let second = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init)
                if posterLines.contains("year"), let second {
                    Text(second)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: layoutSize.width, alignment: .leading)
            .opacity(opened ? 0.55 : 1)
            .animation(previewAnimation, value: opened)
        }
        // Au-dessus des voisines pendant l’élargissement + focusLift.
        .zIndex(opened ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(posterAccessibilityLabel))
    }

    private var posterLines: Set<String> {
        stillWide ? ["title", "year"] : chrome.posterLines
    }

    private var posterAccessibilityLabel: String {
        var parts: [String] = []
        if posterLines.contains("title") {
            parts.append(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
        }
        if posterLines.contains("year") {
            if item.isEpisode {
                parts.append(item.displayTitle)
            } else if let year = item.productionYear {
                parts.append(String(year))
            }
        }
        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
            parts.append("\(Int(progress.rounded())) %")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    @ViewBuilder
    private var cardBadges: some View {
        if item.userData?.played == true {
            Image(systemName: "checkmark.circle.fill")
                .font(Theme.symbol(18))
                .foregroundStyle(.white, Theme.brand500)
                .padding(Theme.px(8))
        } else if item.isSeries, seriesInProgress {
            if let left = item.userData?.unplayedItemCount, left > 0 {
                Text(String(left))
                    .font(Theme.font(Theme.xs, .semibold))
                    .padding(.horizontal, Theme.px(8))
                    .padding(.vertical, Theme.px(2))
                    .background(Capsule().fill(Theme.brand500))
                    .padding(Theme.px(8))
            } else {
                Image(systemName: "play.circle.fill")
                    .font(Theme.symbol(18))
                    .foregroundStyle(.white, Theme.brand500)
                    .padding(Theme.px(8))
            }
        }
    }
}

/// An image that fills its frame, with a plain card while it loads or where there is none.
struct RemoteImage: View {
    let url: URL?
    /// Taille connue (posters / stills Home) — évite un `GeometryReader` par cellule.
    var targetSize: CGSize? = nil

    var body: some View {
        // Takes exactly the frame it's given and clips the picture to it; a filling image would
        // otherwise spill past its frame over whatever is around it.
        // Taille lue ici (pas d’écran global) → downsample ImageIO via `displayScale` dans CachedImage.
        // Un seul fondu : celui de CachedImage (pas d’animation URL / transition en double).
        if let targetSize, targetSize.width > 0, targetSize.height > 0 {
            imageContent(size: targetSize)
                .frame(width: targetSize.width, height: targetSize.height)
                .clipped()
        } else {
            Color.clear
                .overlay {
                    GeometryReader { geometry in
                        imageContent(size: geometry.size)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
                .clipped()
        }
    }

    @ViewBuilder
    private func imageContent(size: CGSize) -> some View {
        CachedImage(url: url, targetSize: size) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            default:
                Rectangle().fill(Theme.gray900)
            }
        }
    }
}

extension View {
    /// Loads again when the screen comes back, as watch state may have moved.
    func refreshOnReturn(_ action: @escaping () async -> Void) -> some View {
        modifier(RefreshOnReturn(action: action))
    }
}

private struct RefreshOnReturn: ViewModifier {
    let action: () async -> Void
    @State private var appeared = false

    func body(content: Content) -> some View {
        content.onAppear {
            if appeared { Task { await action() } }
            appeared = true
        }
    }
}

/// Posters in rows of six, which a page of items shows.
struct PosterGrid: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.isShellPlaceActive) private var placeActive
    let items: [Item]
    /// As many columns as fit, rather than six, for a page that may be narrower than the screen.
    var fitting = false
    /// Catalogues `tv` : grille de cartes paysage (même rail que la Home).
    var wide = false
    /// En dernier pour le trailing closure (`PosterGrid(items:…, wide:…) { … }`).
    var onLast: (() -> Void)? = nil

    private var columns: [GridItem] {
        let size = wide ? WideCard.size.width : PosterLink.width(chrome.posterSize)
        if fitting { return [GridItem(.adaptive(minimum: size, maximum: size), spacing: Theme.px(16))] }
        // Six across at the usual size; as many as the page held at it otherwise.
        let count = Int((Theme.px(168) * 6 + Theme.px(16) * 5 + Theme.px(16)) / (size + Theme.px(16)))
        return Array(repeating: GridItem(.fixed(size), spacing: Theme.px(16)), count: max(count, 1))
    }

    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: items.count)
        for (index, item) in items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        let indexById = itemIndexById
        let lastId = items.last?.id
        return LazyVGrid(
            columns: columns,
            alignment: .leading,
            spacing: Theme.px(28)
        ) {
            ForEach(items) { item in
                PosterLink(item: item, wide: wide, previews: !wide)
                    .onAppear {
                        PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: wide)
                        if item.id == lastId { onLast?() }
                    }
            }
        }
        .pagePadding()
        .padding(.vertical, Theme.px(16))
        .onChange(of: placeActive) { _, active in
            if !active { PosterPrefetch.cancel() }
        }
        .onDisappear { PosterPrefetch.cancel() }
    }
}

/// Prefetch posters voisins (viewport) — même idée que logos IPTV.
enum PosterPrefetch {
    private static var task: Task<Void, Never>?

    static func near(items: [Item], around index: Int, wide: Bool, window: Int = 4) {
        guard !items.isEmpty, index >= 0, index < items.count else { return }
        let lo = max(0, index - 1)
        let hi = min(items.count, index + window + 1)
        let height = wide ? 360 : 504
        let urls = items[lo..<hi].compactMap { item -> URL? in
            if wide {
                return ArtURL.still(item, height: height) ?? ArtURL.backdrop(item, height: height)
            }
            return ArtURL.poster(item, height: height)
        }
        task?.cancel()
        task = Task {
            await ImageMemoryCache.prefetch(urls, maxConcurrent: 4)
        }
    }

    static func cancel() {
        task?.cancel()
        task = nil
    }
}

/// Grille paginée d’un catalogue Stremio (`skip`).
struct CatalogBrowseView: View {
    @EnvironmentObject private var session: Session
    let catalog: StremioCatalogRef
    @State private var items: [Item] = []
    @State private var loading = false
    @State private var started = false
    @State private var exhausted = false

    var body: some View {
        ScrollView {
            PageTitle(text: catalog.title)
            PosterGrid(items: items, wide: catalog.usesWidePosters) { Task { await more() } }
            if loading { ProgressView().padding() }
            if !loading && started && items.isEmpty {
                Text(L("Nothing in this library.")).foregroundStyle(Theme.gray400)
            }
        }
        .edgeToEdge()
        .task {
            guard !started else { return }
            started = true
            await more()
        }
    }

    private func more() async {
        guard !loading, !exhausted else { return }
        loading = true
        defer { loading = false }
        let page = await session.services.catalogs.catalogPage(
            baseURL: catalog.baseURL,
            type: catalog.catalogType,
            catalogID: catalog.catalogID,
            skip: items.count
        )
        if page.isEmpty {
            exhausted = true
            return
        }
        let mapped = StremioLibraryBridge.decorate(
            page.map { $0.asItem() },
            using: session.services.library
        )
        items.append(contentsOf: mapped.filter { new in !items.contains { $0.id == new.id } })
        if page.count < 20 { exhausted = true }
    }
}

// MARK: - Favourites

struct FavouritesView: View {
    @EnvironmentObject private var session: Session
    /// The web app's favourites sorts, newest added first.
    @State private var sort: SortKey = .added
    @State private var descending = true
    @State private var items: [Item] = []
    @State private var loaded = false
    @State private var sortLoadTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            PageTitle(text: L("Favourites"))
            SortFilterBar(filter: .constant(nil), sorts: [.added, .name, .released, .rating], sort: $sort, descending: $descending)
            if loaded && items.isEmpty {
                Text(L("Titles you favourite show here."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pagePadding()
                    .padding(.vertical, pageMargin)
                    .focusable()
            }
            PosterGrid(items: items)
        }
        .edgeToEdge()
        .task { await load() }
        .refreshOnReturn { await load() }
        .reloadOnWatchChange { await load() }
        .onChange(of: "\(sort.rawValue)|\(descending)") { _, _ in
            sortLoadTask?.cancel()
            sortLoadTask = Task { await load() }
        }
        .onDisappear {
            sortLoadTask?.cancel()
            sortLoadTask = nil
        }
    }

    private func load() async {
        _ = try? await session.services.library.pull(force: false)
        var listed = await StremioLibraryBridge.enrichBoard(
            session.services.library.libraryBoard(),
            session: session
        )
        switch sort {
        case .name:
            listed.sort {
                ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == (descending ? .orderedDescending : .orderedAscending)
            }
        case .added, .released, .rating, .runtime:
            if !descending { listed.reverse() }
        }
        guard !Task.isCancelled else { return }
        items = listed
        loaded = true
    }
}

// MARK: - Search

struct SearchView: View {
    @EnvironmentObject private var session: Session
    @Environment(Preferences.self) private var prefs
    @ObservedObject private var reachability = NetworkReachability.shared
    /// Chaîne live (Stremio TV / Twitch) choisie dans les résultats.
    @State private var choice: VersionChoice?
    @State private var term = ""
    @State private var results: [Item] = []
    @State private var searching = false
    @State private var searchError: String?
    /// How far in from the left the search keeps its content, which the grid keyboard makes wide.
    @State private var leadingInset: CGFloat = 0
    @Namespace private var searchScope
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isShellPlaceActive) private var placeActive
    @State private var logoPrefetchTask: Task<Void, Never>?

    /// The grid keyboard, down the left side, rather than the full one across the top.
    private var sideKeyboard: Bool { leadingInset > Theme.px(200) }

    var body: some View {
        ZStack {
            // Measures the room the keyboard leaves, from a view that keeps to it.
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.leading } action: { newValue in
                    if leadingInset != newValue { leadingInset = newValue }
                }
            SearchResultsGrid(
                edges: sideKeyboard ? .trailing : .horizontal,
                results: results,
                combineSearch: prefs.combineSearch,
                searching: searching,
                term: term,
                isOffline: !reachability.isOnline,
                searchError: searchError,
                onPlayLive: { item in
                    choice = VersionChoice(item: item, startMs: nil, mode: .straight)
                },
                onRetry: { Task { await search() } }
            )
        }
        .searchable(text: $term, prompt: L("Movies, shows and channels"))
        .focusScope(searchScope)
        .prefersDefaultFocus(true, in: searchScope)
        .playFlow($choice)
        .task(id: term) { await search() }
        .onChange(of: placeActive) { _, active in
            if !active { cancelLogoPrefetch() }
        }
        .onDisappear { cancelLogoPrefetch() }
    }

    private func cancelLogoPrefetch() {
        logoPrefetchTask?.cancel()
        logoPrefetchTask = nil
    }

    private func search() async {
        cancelLogoPrefetch()
        let query = term
        guard query.count >= 2 else {
            if !results.isEmpty { results = [] }
            searchError = nil
            return
        }
        // Waits for typing to pause.
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, term == query else { return }
        // SWR : ne vide pas les résultats précédents pendant la frappe.
        searching = true
        searchError = nil
        defer { if term == query { searching = false } }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard !Task.isCancelled, term == query else { return }

        async let stremioTask = session.services.catalogs.search(
            query: query,
            addons: session.services.installed
        )
        async let twitchTask = Self.twitchSearch(query: query)
        async let iptvTask = Self.iptvSearch(query: query)

        let metas = await stremioTask
        let twitchItems = await twitchTask
        let iptvItems = await iptvTask
        guard !Task.isCancelled, term == query else { return }

        let stremioItems = StremioLibraryBridge.decorate(
            metas.map { $0.asItem() }.filter { !$0.isChannel },
            using: session.services.library
        )
        // IPTV (`TvChannel`) en tête : lookup store local, puis Stremio live / Twitch / catalogue.
        let merged = iptvItems + stremioItems + twitchItems
        if results != merged { results = merged }
        if results.isEmpty && !reachability.isOnline && iptvItems.isEmpty {
            searchError = L("You're offline. Check the network and try again.")
        }
        guard !Task.isCancelled, placeActive, !iptvItems.isEmpty else { return }
        let pixels = ImageMemoryCache.maxPixelSize(
            for: CGSize(width: Theme.px(160), height: Theme.px(90)),
            scale: displayScale
        )
        let urls = IPTVStore.shared.logoURLs(for: iptvItems.map(\.id))
        logoPrefetchTask = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
    }

    /// Catalogue IPTV local (M3U / Xtream déjà chargé) — ne bloque pas Stremio / Twitch.
    private static func iptvSearch(query: String) async -> [Item] {
        let store = IPTVStore.shared
        guard store.configured else { return [] }
        if !store.isReady {
            await store.reload(force: false)
        }
        guard store.isReady else { return [] }
        return store.searchChannels(matching: query, limit: 40)
    }

    /// Helix search si compte lié ; sinon [] (ne bloque pas la recherche addons).
    private static func twitchSearch(query: String) async -> [Item] {
        do {
            let streams = try await TwitchService.shared.search(query: query, limit: 20, liveOnly: false)
            return streams.map(TwitchItemBridge.streamItem)
        } catch {
            return []
        }
    }
}

/// Grille résultats : partition live / Twitch / catalogue une seule fois (frontière d’invalidation).
private struct SearchResultsGrid: View {
    let edges: Edge.Set
    let results: [Item]
    let combineSearch: Bool
    let searching: Bool
    let term: String
    let isOffline: Bool
    let searchError: String?
    let onPlayLive: (Item) -> Void
    let onRetry: () -> Void

    var body: some View {
        let iptv = results.filter(\.isChannel)
        let live = results.filter(\.isStremioLive)
        let twitch = results.filter(\.isTwitchStream)
        let catalog = results.filter { !$0.isStremioLive && !$0.isTwitchStream && !$0.isChannel }

        ScrollView {
            if !iptv.isEmpty {
                SearchIPTVRail(items: iptv, onPlay: onPlayLive)
            }
            if !live.isEmpty {
                SearchLiveRail(items: live, onPlay: onPlayLive)
            }
            if !twitch.isEmpty {
                SearchTwitchRail(items: twitch, onPlay: onPlayLive)
            }
            SearchCatalogSection(items: catalog, combineSearch: combineSearch)
            if searching && results.isEmpty {
                ContentSkeletonGrid(count: 12, style: .poster)
            } else if !searching && term.count >= 2 && results.isEmpty {
                ContentStateView(
                    phase: ScreenContentState.phase(
                        isOffline: isOffline,
                        hasContent: false,
                        isLoading: false,
                        error: searchError
                    ),
                    errorMessage: searchError,
                    emptyMessage: L("No results for “%@”.", "\(term)"),
                    onRetry: onRetry
                ) { EmptyView() }
            }
        }
        // Edge to edge across, but under the full keyboard, which takes the top of the screen:
        // ignoring that inset or drawing past the scroll view put results behind it. The grid
        // keyboard takes the left instead, so then only the right is ignored.
        .ignoresSafeArea(edges: edges)
        .focusSection()
    }
}

private struct SearchIPTVRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Live TV")).font(Theme.font(Theme.xl, .semibold)).pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { channel in
                        ChannelCard(channel: channel, airing: nil) { onPlay(channel) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

private struct SearchLiveRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Channels")).font(Theme.font(Theme.xl, .semibold)).pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { channel in
                        ChannelCard(channel: channel, airing: nil) { onPlay(channel) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

private struct SearchTwitchRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Twitch")).font(Theme.font(Theme.xl, .semibold)).pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { item in
                        TwitchCard(item: item) { onPlay(item) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

private struct SearchCatalogSection: View {
    let items: [Item]
    let combineSearch: Bool

    var body: some View {
        if combineSearch {
            PosterGrid(items: items, fitting: true)
        } else {
            let movies = items.filter { $0.type == "Movie" }
            let shows = items.filter(\.isSeries)
            let other = items.filter { $0.type != "Movie" && !$0.isSeries }
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                if !movies.isEmpty {
                    Text(L("Movies")).font(Theme.font(Theme.xl, .semibold)).pagePadding()
                    PosterGrid(items: movies, fitting: true)
                }
                if !shows.isEmpty {
                    Text(L("Shows")).font(Theme.font(Theme.xl, .semibold)).pagePadding()
                    PosterGrid(items: shows, fitting: true)
                }
                if !other.isEmpty {
                    PosterGrid(items: other, fitting: true)
                }
            }
        }
    }
}

// MARK: - Sorts and filters

enum SortKey: String, CaseIterable {
    case name, added, released, rating, runtime

    var title: String {
        switch self {
        case .name: return L("Name")
        case .added: return L("Date added")
        case .released: return L("Release date")
        case .rating: return L("Rating")
        case .runtime: return L("Runtime")
        }
    }

    /// Names read A to Z first; the rest newest, highest or longest first.
    var startsDescending: Bool { self != .name }
}

enum ItemFilter: String, CaseIterable {
    case unplayed, resumable, played, favorite

    var title: String {
        switch self {
        case .unplayed: return L("Unwatched")
        case .resumable: return L("In progress")
        case .played: return L("Watched")
        case .favorite: return L("Favourites")
        }
    }
}

/// Pills for a page's filters and sorts: choosing the sort it's on turns its direction round.
struct SortFilterBar: View {
    var filters: [ItemFilter] = []
    @Binding var filter: ItemFilter?
    var sorts: [SortKey] = []
    @Binding var sort: SortKey
    @Binding var descending: Bool

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(8)) {
                if !filters.isEmpty {
                    Button(L("All")) { filter = nil }
                        .buttonStyle(SoftPillStyle(selected: filter == nil))
                    ForEach(filters, id: \.self) { option in
                        Button(option.title) { filter = option }
                            .buttonStyle(SoftPillStyle(selected: filter == option))
                    }
                }
                if !filters.isEmpty && !sorts.isEmpty {
                    Rectangle().fill(.white.opacity(0.15)).frame(width: Theme.px(1), height: Theme.px(24))
                        .padding(.horizontal, Theme.px(8))
                }
                ForEach(sorts, id: \.self) { option in
                    Button {
                        if sort == option { descending.toggle() } else {
                            sort = option
                            descending = option.startsDescending
                        }
                    } label: {
                        HStack(spacing: Theme.px(4)) {
                            Text(option.title)
                            if sort == option {
                                Image(systemName: descending ? "arrow.down" : "arrow.up")
                                    .font(Theme.symbol(11, weight: .semibold))
                            }
                        }
                    }
                    .buttonStyle(SoftPillStyle(selected: sort == option))
                }
            }
            .pagePadding()
            .padding(.vertical, Theme.px(8))
        }
        .scrollClipDisabled()
        .focusSection()
    }
}
