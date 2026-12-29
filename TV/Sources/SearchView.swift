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
    @Namespace private var searchScope
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isShellPlaceActive) private var placeActive
    @State private var logoPrefetchTask: Task<Void, Never>?

    var body: some View {
        SearchResultsGrid(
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
            searching = false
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

        let stremioOutcome = await stremioTask
        let twitchItems = await twitchTask
        let iptvItems = await iptvTask
        guard !Task.isCancelled, term == query else { return }

        let stremioItems = StremioLibraryBridge.decorate(
            stremioOutcome.metas.map { $0.asItem() }.filter { !$0.isChannel },
            using: session.services.library
        )
        // IPTV (`TvChannel`) en tête : lookup store local, puis Stremio live / Twitch / catalogue.
        let merged = iptvItems + stremioItems + twitchItems
        if results != merged { results = merged }
        if results.isEmpty {
            if !reachability.isOnline && iptvItems.isEmpty {
                searchError = L("You're offline. Check the network and try again.")
            } else if stremioOutcome.isTotalFailure && !stremioOutcome.displayableFailures.isEmpty {
                // Échec total des addons Stremio, sans résultat d'aucune autre source :
                // ne pas le présenter comme une recherche vide. Un succès partiel reste discret.
                searchError = L("Couldn't load results from your addons. Try again.")
            }
        }
        guard !Task.isCancelled, placeActive, !iptvItems.isEmpty else { return }
        let pixels = ImageMemoryCache.maxPixelSize(
            for: CGSize(
                width: EnglobedDesign.gridWidth4,
                height: EnglobedDesign.gridWidth4 * 9 / 16
            ),
            scale: displayScale
        )
        let urls = IPTVStore.shared.logoURLs(for: iptvItems.map(\.id))
        logoPrefetchTask = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
    }

    /// Catalogue IPTV déjà en mémoire (chargé via Live TV) — pas de fetch réseau ici.
    private static func iptvSearch(query: String) async -> [Item] {
        let store = IPTVStore.shared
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
