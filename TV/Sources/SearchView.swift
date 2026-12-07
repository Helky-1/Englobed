import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

struct SearchView: View {
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Bindable private var reachability = NetworkReachability.shared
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
