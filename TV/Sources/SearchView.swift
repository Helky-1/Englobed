import EnglobeDCore
import Foundation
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
    @State private var searchErrors: [String] = []
    @State private var searchWarnings: [String] = []
    @State private var noSearchSourceMessage: String?
    @State private var searchDebouncer = SearchDebouncer()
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
            searching = false
            cancelLogoPrefetch()
        }
    }

    private func cancelLogoPrefetch() {
        logoPrefetchTask?.cancel()
        logoPrefetchTask = nil
    }

    private func retrySearch() {
        let query = term
        searchDebouncer.schedule(after: .zero) { token in
            await self.performSearch(token: token, query: query)
        }
    }

    private func search() {
        let query = term
        cancelLogoPrefetch()
        guard query.count >= 2 else {
            searchDebouncer.cancel()
            resetSearchState()
            return
        }
        searchDebouncer.schedule(after: .milliseconds(500)) { token in
            await self.performSearch(token: token, query: query)
        }
    }

    private func resetSearchState() {
        searching = false
        if !results.isEmpty { results = [] }
        searchErrors = []
        searchWarnings = []
        noSearchSourceMessage = nil
    }

    private func performSearch(token: SearchDebounceToken, query: String) async {
        guard isCurrentSearch(token, query: query) else { return }
        cancelLogoPrefetch()
        guard query.count >= 2 else {
            resetSearchState()
            return
        }
        // SWR : ne vide pas les résultats précédents pendant la frappe.
        searching = true
        searchErrors = []
        searchWarnings = []
        noSearchSourceMessage = nil
        defer { if isCurrentSearch(token, query: query) { searching = false } }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard isCurrentSearch(token, query: query) else { return }

        async let stremioTask = session.services.catalogs.search(
            query: query,
            addons: session.services.installed
        )
        async let twitchTask = Self.twitchSearch(query: query)
        async let iptvTask = Self.iptvSearch(query: query)

        let stremioOutcome = await stremioTask
        let twitchOutcome = await twitchTask
        let iptvOutcome = await iptvTask
        guard isCurrentSearch(token, query: query) else { return }

        let stremioItems = StremioLibraryBridge.decorate(
            stremioOutcome.metas.map { $0.asItem() }.filter { !$0.isChannel },
            using: session.services.library
        )
        let twitchItems = twitchOutcome.items
        let iptvItems = iptvOutcome.items
        // IPTV (`TvChannel`) en tête : lookup store local, puis Stremio live / Twitch / catalogue.
        let merged = iptvItems + stremioItems + twitchItems
        if results != merged { results = merged }
        var errors: [String] = []
        var warnings: [String] = []
        if stremioOutcome.hasNoSource {
            noSearchSourceMessage = L("Aucun catalogue d'addon ne permet cette recherche.")
        } else if stremioOutcome.isTotalFailure && !stremioOutcome.displayableFailures.isEmpty {
            errors.append(L("Couldn't load results from your addons. Try again."))
        } else if stremioOutcome.succeededCount > 0 && !stremioOutcome.displayableFailures.isEmpty {
            warnings.append(L("Some addons couldn't be reached."))
        }
        for notice in iptvOutcome.notices {
            if merged.isEmpty && !iptvOutcome.isLoading {
                errors.append(notice)
            } else {
                warnings.append(notice)
            }
        }
        if let failure = twitchOutcome.failure {
            switch failure {
            case .cancelled:
                break
            case .network(let message), .provider(let message):
                if merged.isEmpty {
                    errors.append(message)
                } else {
                    warnings.append(message)
                }
            }
        }
        searchErrors = errors
        searchWarnings = warnings
        guard isCurrentSearch(token, query: query), placeActive, !iptvItems.isEmpty else { return }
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

    private func isCurrentSearch(_ token: SearchDebounceToken, query: String) -> Bool {
        !Task.isCancelled && searchDebouncer.isCurrent(token) && term == query
    }

    /// Catalogue IPTV déjà en mémoire (chargé via Live TV) — pas de fetch réseau ici.
    private static func iptvSearch(query: String) async -> IPTVSearchOutcome {
        let store = IPTVStore.shared
        let items = store.isReady ? store.searchChannels(matching: query, limit: 40) : []
        var notices: [String] = []
        if store.configured {
            if store.loading {
                notices.append([L("Live TV"), L("Loading local data…")].joined(separator: "\n"))
            }
            if store.channelsById.isEmpty {
                if let error = store.error { notices.append(error) }
            } else {
                for (providerID, message) in store.providerErrors.sorted(by: { $0.key < $1.key }) {
                    let providerName = IPTVProviderStore.provider(id: providerID)?.name ?? L("Live TV")
                    notices.append([providerName, message].joined(separator: "\n"))
                }
            }
        }
        return IPTVSearchOutcome(
            items: items,
            notices: notices,
            isLoading: store.configured && store.loading
        )
    }

    private static func twitchSearch(query: String) async -> TwitchSearchOutcome {
        do {
            let streams = try await TwitchService.shared.search(query: query, limit: 20, liveOnly: false)
            return TwitchSearchOutcome(
                items: streams.map(TwitchItemBridge.streamItem),
                failure: nil
            )
        } catch is CancellationError {
            return TwitchSearchOutcome(items: [], failure: .cancelled)
        } catch let error as TwitchError where error == .cancelled {
            return TwitchSearchOutcome(items: [], failure: .cancelled)
        } catch let error as URLError {
            if error.code == .cancelled {
                return TwitchSearchOutcome(items: [], failure: .cancelled)
            }
            let message = [L("Couldn't load Twitch"), error.localizedDescription]
                .joined(separator: "\n")
            return TwitchSearchOutcome(items: [], failure: .network(message))
        } catch let error as TwitchError {
            return TwitchSearchOutcome(
                items: [],
                failure: .provider(twitchErrorMessage(for: error))
            )
        } catch {
            let message = [L("Couldn't load Twitch"), error.localizedDescription]
                .joined(separator: "\n")
            return TwitchSearchOutcome(items: [], failure: .provider(message))
        }
    }

    private static func twitchErrorMessage(for error: TwitchError) -> String {
        switch error {
        case .unauthorized, .expired:
            return L("Session Twitch expirée. Reconnecte ton compte.")
        case .rateLimited:
            return L("Trop de requêtes Twitch. Réessaie dans un instant.")
        case .notConfigured:
            return L("Twitch n’est pas configuré sur cette Apple TV.")
        case .cancelled:
            return L("Annulé.")
        case .notFound, .decoding, .httpStatus, .proxyUnavailable, .proxyPassthrough, .message:
            return L("Couldn't load Twitch")
        }
    }
}

private struct IPTVSearchOutcome {
    let items: [Item]
    let notices: [String]
    let isLoading: Bool
}

private enum TwitchSearchFailure {
    case network(String)
    case provider(String)
    case cancelled
}

private struct TwitchSearchOutcome {
    let items: [Item]
    let failure: TwitchSearchFailure?
}
