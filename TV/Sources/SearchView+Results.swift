import EnglobeDCore
import SwiftUI

struct SearchResultsGrid: View {
    @Environment(\.cardChrome) private var chrome
    let results: [Item]
    let combineSearch: Bool
    let searching: Bool
    let term: String
    let isOffline: Bool
    let searchError: String?
    let onPlayLive: (Item) -> Void
    let onRetry: () -> Void

    private var gridWidth: CGFloat { HomeCompactLayout.posterWidth(for: chrome.posterSize) }

    var body: some View {
        let iptv = results.filter(\.isChannel)
        let live = results.filter(\.isStremioLive)
        let twitch = results.filter(\.isTwitchStream)
        let catalog = results.filter { !$0.isStremioLive && !$0.isTwitchStream && !$0.isChannel }

        ScrollView {
            if isOffline && !results.isEmpty {
                EnglobedOfflineBanner(
                    message: L("You're offline. Check the network and try again."),
                    actionTitle: L("Try again"),
                    onAction: onRetry
                )
                .padding(.bottom, EnglobedTheme.Design.space24)
            }
            if term.count < 2 && results.isEmpty && !searching {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: L("Start typing to search movies, shows and channels.")
                )
            } else {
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
                    RefonteSkeletonGrid(cardWidth: gridWidth)
                } else if !searching && term.count >= 2 && results.isEmpty {
                    EnglobedMessageStateView(
                        kind: isOffline ? .offline : (searchError == nil ? .empty : .error),
                        message: searchError ?? (isOffline
                            ? L("You're offline. Check the network and try again.")
                            : L("No results for “%@”.", "\(term)")),
                        actionTitle: L("Try again"),
                        onAction: onRetry
                    )
                }
            }
        }
        .edgeToEdge()
        .focusSection()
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
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
                if !movies.isEmpty {
                    sectionTitle(L("Movies"))
                    grid(movies)
                }
                if !shows.isEmpty {
                    sectionTitle(L("Shows"))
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

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
