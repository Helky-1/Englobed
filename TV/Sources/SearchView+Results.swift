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

    private var gridWidth: CGFloat { PosterLink.width(chrome.posterSize) }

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
                    RefonteSkeletonGrid(width: gridWidth)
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
                SearchTwitchCard(item: item) { onPlay(item) }
            }
        }
        .focusSection()
    }
}

struct SearchTwitchCard: View {
    let item: Item
    let action: () -> Void

    private var subtitle: String {
        [item.seriesName, item.overview].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        MediaCard(
            title: item.name ?? "",
            subtitle: subtitle,
            systemImage: "play.rectangle",
            artworkURL: ArtURL.still(item, height: 462),
            shape: .video169,
            width: EnglobedTheme.Design.gridWidth4,
            badgeText: L("Direct"),
            isLive: true,
            accessibilityLabelText: [item.seriesName, item.name, item.overview, L("Direct")]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: ", "),
            action: action
        )
    }
}

struct SearchCatalogSection: View {
    let items: [Item]
    let combineSearch: Bool

    var body: some View {
        if combineSearch {
            PosterGrid(items: items, fitting: true)
        } else {
            let movies = items.filter { $0.type == "Movie" }
            let shows = items.filter(\.isSeries)
            let other = items.filter { $0.type != "Movie" && !$0.isSeries }
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
                if !movies.isEmpty {
                    sectionTitle(L("Movies"))
                    PosterGrid(items: movies, fitting: true)
                }
                if !shows.isEmpty {
                    sectionTitle(L("Shows"))
                    PosterGrid(items: shows, fitting: true)
                }
                if !other.isEmpty {
                    PosterGrid(items: other, fitting: true)
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
