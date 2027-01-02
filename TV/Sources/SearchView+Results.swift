import EnglobeDCore
import SwiftUI

struct SearchResultsGrid: View {
    @Environment(\.cardChrome) private var chrome
    let results: [Item]
    let combineSearch: Bool
    let searching: Bool
    let term: String
    let isOffline: Bool
    let searchErrors: [String]
    let searchWarnings: [String]
    let noSearchSourceMessage: String?
    let onPlayLive: (Item) -> Void
    let onRetry: () -> Void

    private var gridWidth: CGFloat { HomeCompactLayout.posterWidth(for: chrome.posterSize) }
    private var noResultsMessage: String { L("No results for “%@”.", "\(term)") }
    private var searchError: String? {
        searchErrors.isEmpty ? nil : searchErrors.joined(separator: "\n")
    }
    private var searchWarning: String? {
        searchWarnings.isEmpty ? nil : searchWarnings.joined(separator: "\n")
    }

    private var emptyStateMessage: String {
        var messages: [String] = []
        if isOffline { messages.append(L("You're offline. Check the network and try again.")) }
        if let searchError { messages.append(searchError) }
        if let noSearchSourceMessage { messages.append(noSearchSourceMessage) }
        if let searchWarning {
            if messages.isEmpty { messages.append(noResultsMessage) }
            messages.append(searchWarning)
        }
        if !messages.isEmpty { return messages.joined(separator: "\n") }
        return noResultsMessage
    }

    private var inlineNotice: String? {
        let notices = [noSearchSourceMessage, searchWarning].compactMap { $0 }
        return notices.isEmpty ? nil : notices.joined(separator: "\n")
    }

    private var emptyStateKind: EnglobedMessageStateView.Kind {
        if searchError != nil { return .error }
        if isOffline { return .offline }
        return .empty
    }

    var body: some View {
        let iptv = results.filter(\.isChannel)
        let live = results.filter(\.isStremioLive)
        let twitch = results.filter(\.isTwitchStream)
        let catalog = results.filter { !$0.isStremioLive && !$0.isTwitchStream && !$0.isChannel }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                if isOffline && !results.isEmpty {
                    EnglobedOfflineBanner(
                        message: L("You're offline. Check the network and try again."),
                        actionTitle: L("Try again"),
                        onAction: onRetry
                    )
                }
                if let searchError, !results.isEmpty {
                    MediaErrorView(
                        message: searchError,
                        retryTitle: L("Try again"),
                        onRetry: onRetry
                    )
                }
                if let notice = inlineNotice, !results.isEmpty {
                    Text(notice)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .contain)
                }
                if term.count < 2 && results.isEmpty && !searching {
                    EnglobedMessageStateView(
                        kind: .empty,
                        message: L("Start typing to search movies, shows and channels.")
                    )
                }
                // Emplacements fixes par source : ids stables, ordre d'affichage
                // indépendant de l'ordre d'arrivée des réponses.
                if !iptv.isEmpty {
                    SearchIPTVRail(items: iptv, onPlay: onPlayLive)
                        .id("search.iptv")
                }
                if !live.isEmpty {
                    SearchLiveRail(items: live, onPlay: onPlayLive)
                        .id("search.live")
                }
                if !twitch.isEmpty {
                    SearchTwitchRail(items: twitch, onPlay: onPlayLive)
                        .id("search.twitch")
                }
                if !catalog.isEmpty || searching {
                    SearchCatalogSection(items: catalog, combineSearch: combineSearch)
                        .id("search.catalog")
                }
                // « Aucun résultat » et erreur plein écran seulement quand les
                // 3 sources ont répondu (searching = une source manque encore).
                if searching && results.isEmpty {
                    RefonteSkeletonGrid(cardWidth: gridWidth)
                } else if !searching && term.count >= 2 && results.isEmpty {
                    EnglobedMessageStateView(
                        kind: emptyStateKind,
                        message: emptyStateMessage,
                        actionTitle: L("Try again"),
                        onAction: onRetry
                    )
                }
                // Tant qu'une source manque et que des résultats sont affichés :
                // indicateur discret en bas, non focusable.
                if searching && !results.isEmpty {
                    pendingIndicator
                }
            }
        }
        .edgeToEdge()
        .focusSection()
    }

    private var pendingIndicator: some View {
        HStack(spacing: EnglobedDesign.space8) {
            ProgressView()
                .scaleEffect(0.7)
            Text(L("Searching…"))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SearchIPTVRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        Shelf(title: L("Live TV"), isEmpty: items.isEmpty, emptyMessage: L("Nothing here yet.")) {
            ForEach(items) { channel in
                ChannelCard(channel: channel, airing: nil) { onPlay(channel) }
            }
        }
        .focusSection()
    }
}

struct SearchLiveRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        Shelf(title: L("Channels"), isEmpty: items.isEmpty, emptyMessage: L("Nothing here yet.")) {
            ForEach(items) { channel in
                ChannelCard(channel: channel, airing: nil) { onPlay(channel) }
            }
        }
        .focusSection()
    }
}

struct SearchTwitchRail: View {
    let items: [Item]
    let onPlay: (Item) -> Void

    var body: some View {
        Shelf(title: L("Twitch"), isEmpty: items.isEmpty, emptyMessage: L("Nothing here yet.")) {
            ForEach(items) { item in
                TwitchCard(item: item) { onPlay(item) }
            }
        }
        .focusSection()
    }
}

struct SearchCatalogSection: View {
    @Environment(\.cardChrome) private var chrome
    let items: [Item]
    let combineSearch: Bool

    /// Même gabarit que les rangées de l'Accueil : largeur fixe, titres sur 1 ligne.
    private var cardWidth: CGFloat { HomeCompactLayout.posterWidth(for: chrome.posterSize) }

    var body: some View {
        if combineSearch {
            grid(items)
        } else {
            let movies = items.filter { $0.type == "Movie" }
            let shows = items.filter(\.isSeries)
            let other = items.filter { $0.type != "Movie" && !$0.isSeries }
            VStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                if !movies.isEmpty {
                    SectionHeader(L("Movies"))
                    grid(movies)
                }
                if !shows.isEmpty {
                    SectionHeader(L("Shows"))
                    grid(shows)
                }
                if !other.isEmpty {
                    grid(other)
                }
            }
        }
    }

    private func grid(_ items: [Item]) -> some View {
        PosterGrid(
            items: items,
            cardWidth: cardWidth,
            titleLineLimit: HomeCompactLayout.titleLineLimit,
            subtitleLineLimit: HomeCompactLayout.subtitleLineLimit
        )
    }
}
