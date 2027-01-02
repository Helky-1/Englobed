import EnglobeDCore
import Foundation
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

struct SearchView: View {
    // Non-`private` : lus/écrits depuis `SearchView+Search.swift` (autre fichier → `private` impossible).
    @Environment(Session.self) var session
    @Environment(Preferences.self) private var prefs
    @Bindable private var reachability = NetworkReachability.shared
    /// Chaîne live (Stremio TV / Twitch) choisie dans les résultats.
    @State private var choice: VersionChoice?
    @State var term = ""
    /// Résultats par source, publiés dès que chaque source répond (ordre fixe).
    @State var aggregation = SearchSourceAggregation<SearchSource, Item>(sources: SearchSource.allCases)
    @State var queryGeneration = 0
    @State var searchErrors: [String] = []
    @State var searchWarnings: [String] = []
    @State var noSearchSourceMessage: String?
    /// Réponses des sources, conservées pour la décision erreur/avertissement prise à la fin.
    @State var stremioPayload: CatalogSearchOutcome?
    @State var iptvPayload: IPTVSearchOutcome?
    @State var twitchPayload: TwitchSearchOutcome?
    @State private var searchDebouncer = SearchDebouncer()
    @Namespace private var searchScope
    @Environment(\.displayScale) var displayScale
    @Environment(\.isShellPlaceActive) var placeActive
    @State var logoPrefetchTask: Task<Void, Never>?

    private var results: [Item] { aggregation.mergedItems }
    private var searching: Bool { aggregation.queryInFlight }

    var body: some View {
        SearchResultsGrid(
            results: results,
            combineSearch: prefs.combineSearch,
            searching: searching,
            term: term,
            isOffline: !reachability.isOnline,
            searchErrors: searchErrors,
            searchWarnings: searchWarnings,
            noSearchSourceMessage: noSearchSourceMessage,
            onPlayLive: { item in
                choice = VersionChoice(item: item, startMs: nil, mode: .straight)
            },
            onRetry: retrySearch
        )
        .searchable(text: $term, prompt: L("Movies, shows and channels"))
        .focusScope(searchScope)
        .prefersDefaultFocus(true, in: searchScope)
        .playFlow($choice)
        .task(id: term) { search() }
        .onChange(of: placeActive) { _, active in
            if !active { cancelLogoPrefetch() }
        }
        .onDisappear {
            searchDebouncer.cancel()
            cancelLogoPrefetch()
        }
    }

    func cancelLogoPrefetch() {
        logoPrefetchTask?.cancel()
        logoPrefetchTask = nil
    }

    private func retrySearch() {
        guard term.count >= 2 else { return }
        scheduleSearch(after: .zero, query: term)
    }

    private func search() {
        let query = term
        cancelLogoPrefetch()
        guard query.count >= 2 else {
            searchDebouncer.cancel()
            resetSearchState()
            return
        }
        scheduleSearch(after: .milliseconds(500), query: query)
    }

    /// Nouvelle requête : les anciennes listes restent affichées (SWR), toutes
    /// les sources redeviennent « en attente », les avis de la requête précédente
    /// sont effacés (la décision erreur/avertissement est reprise à la fin).
    private func scheduleSearch(after delay: Duration, query: String) {
        queryGeneration += 1
        let generation = queryGeneration
        aggregation.beginQuery(token: generation)
        clearNotices()
        searchDebouncer.schedule(after: delay) { token in
            await self.performSearch(token: token, query: query, generation: generation)
        }
    }

    /// Moins de 2 caractères : tout est vidé et annulé.
    private func resetSearchState() {
        queryGeneration += 1
        aggregation.reset(token: queryGeneration)
        clearNotices()
    }

    private func clearNotices() {
        searchErrors = []
        searchWarnings = []
        noSearchSourceMessage = nil
        stremioPayload = nil
        iptvPayload = nil
        twitchPayload = nil
    }

    func isCurrentSearch(_ token: SearchDebounceToken, query: String) -> Bool {
        !Task.isCancelled && searchDebouncer.isCurrent(token) && term == query
    }
}

enum SearchSource: String, CaseIterable, Hashable {
    case iptv, stremio, twitch
}
