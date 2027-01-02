import EnglobeDCore
import Foundation
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

// MARK: - Recherche progressive, source par source

extension SearchView {
    /// Lance les 3 sources dans un TaskGroup ; chacune publie ses résultats dès
    /// qu'elle répond. Une réponse périmée (autre requête) est ignorée.
    func performSearch(token: SearchDebounceToken, query: String, generation: Int) async {
        guard isCurrentSearch(token, query: query) else { return }
        cancelLogoPrefetch()
        guard query.count >= 2 else { return }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard isCurrentSearch(token, query: query) else { return }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.searchStremio(token: token, query: query, generation: generation) }
            group.addTask { await self.searchTwitch(token: token, query: query, generation: generation) }
            group.addTask { await self.searchIPTV(token: token, query: query, generation: generation) }
        }
    }

    /// Stremio publie dès sa réponse : catalogue décoré, hors chaînes live.
    func searchStremio(token: SearchDebounceToken, query: String, generation: Int) async {
        let outcome = await session.services.catalogs.search(
            query: query,
            addons: session.services.installed
        )
        guard isCurrentSearch(token, query: query), generation == queryGeneration else { return }
        let items = StremioLibraryBridge.decorate(
            outcome.metas.map { $0.asItem() }.filter { !$0.isChannel },
            using: session.services.library
        )
        guard aggregation.respond(source: .stremio, token: generation, items: items) else { return }
        stremioPayload = outcome
        finishIfComplete(generation: generation)
    }

    func searchTwitch(token: SearchDebounceToken, query: String, generation: Int) async {
        let outcome = await Self.twitchSearch(query: query)
        guard isCurrentSearch(token, query: query), generation == queryGeneration else { return }
        guard aggregation.respond(source: .twitch, token: generation, items: outcome.items) else { return }
        twitchPayload = outcome
        finishIfComplete(generation: generation)
    }

    func searchIPTV(token: SearchDebounceToken, query: String, generation: Int) async {
        let outcome = await Self.iptvSearch(query: query)
        guard isCurrentSearch(token, query: query), generation == queryGeneration else { return }
        guard aggregation.respond(source: .iptv, token: generation, items: outcome.items) else { return }
        iptvPayload = outcome
        // Préchargement des logos dès que l'IPTV répond.
        prefetchIPTVLogos(for: outcome.items)
        finishIfComplete(generation: generation)
    }

    /// Toutes les sources ont répondu : décision erreur ou avertissement sur les
    /// résultats fusionnés (règles inchangées), prise une seule fois, à la fin.
    func finishIfComplete(generation: Int) {
        guard generation == queryGeneration, aggregation.isComplete else { return }
        let merged = aggregation.mergedItems
        var errors: [String] = []
        var warnings: [String] = []
        if let stremioPayload {
            if stremioPayload.hasNoSource {
                noSearchSourceMessage = L("No addon catalog supports this search.")
            } else if stremioPayload.isTotalFailure && !stremioPayload.displayableFailures.isEmpty {
                errors.append(L("Couldn't load results from your addons. Try again."))
            } else if stremioPayload.succeededCount > 0 && !stremioPayload.displayableFailures.isEmpty {
                warnings.append(L("Some addons couldn't be reached."))
            }
        }
        if let iptvPayload {
            for notice in iptvPayload.notices {
                if merged.isEmpty && !iptvPayload.isLoading {
                    errors.append(notice)
                } else {
                    warnings.append(notice)
                }
            }
        }
        if let twitchPayload, let failure = twitchPayload.failure {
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
    }

    func prefetchIPTVLogos(for items: [Item]) {
        guard placeActive, !items.isEmpty else { return }
        let pixels = ImageMemoryCache.maxPixelSize(
            for: CGSize(
                width: EnglobedDesign.gridWidth4,
                height: EnglobedDesign.gridWidth4 * 9 / 16
            ),
            scale: displayScale
        )
        let urls = IPTVStore.shared.logoURLs(for: items.map(\.id))
        logoPrefetchTask = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
    }

    /// Catalogue IPTV déjà en mémoire (chargé via Live TV) — pas de fetch réseau ici.
    static func iptvSearch(query: String) async -> IPTVSearchOutcome {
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

    static func twitchSearch(query: String) async -> TwitchSearchOutcome {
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

    static func twitchErrorMessage(for error: TwitchError) -> String {
        switch error {
        case .unauthorized, .expired:
            return L("Twitch session expired. Reconnect your account.")
        case .rateLimited:
            return L("Too many Twitch requests. Try again in a moment.")
        case .notConfigured:
            return L("Twitch is not configured on this Apple TV.")
        case .cancelled:
            return L("Canceled.")
        case .notFound, .decoding, .httpStatus, .proxyUnavailable, .proxyPassthrough, .message:
            return L("Couldn't load Twitch")
        }
    }
}

struct IPTVSearchOutcome {
    let items: [Item]
    let notices: [String]
    let isLoading: Bool
}

enum TwitchSearchFailure {
    case network(String)
    case provider(String)
    case cancelled
}

struct TwitchSearchOutcome {
    let items: [Item]
    let failure: TwitchSearchFailure?
}
