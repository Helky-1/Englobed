import EnglobeDCore
import SwiftUI

/// Grille résultats : partition live / Twitch / catalogue une seule fois (frontière d’invalidation).
struct SearchResultsGrid: View {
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

struct SearchIPTVRail: View {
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

struct SearchLiveRail: View {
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

struct SearchTwitchRail: View {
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
