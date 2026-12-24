import SwiftUI
import YouTubeKit

struct YouTubeBrowserContentView: View {
    @Bindable var store: YouTubeStore
    let onOpen: (YouTubeDiscoveryItem) -> Void
    let onOpenItem: (Item) -> Void

    var body: some View {
        Group {
            if store.section == .home {
                LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
                    if let first = store.homePage?.items.first {
                        YouTubeHeroView(item: first) {
                            onOpen(first)
                        }
                    }
                    YouTubeLocalHomeView(onOpen: onOpenItem, onOpenCollection: onOpen) {
                        YouTubePageContentView(
                            page: store.homePage,
                            phase: store.homePhase,
                            isLoadingMore: store.isLoadingMore,
                            paginationError: store.paginationError,
                            showsHero: false,
                            usesGrid: false,
                            onRetry: retry,
                            onLoadMore: loadMore,
                            onOpen: onOpen,
                            focusScopeID: focusScopeID,
                            sectionTitle: L("For you")
                        )
                    }
                }
            } else if store.section == .library {
                YouTubeLocalHomeView(
                    onOpen: onOpenItem,
                    onOpenCollection: onOpen,
                    hidesEmptySections: false
                ) {
                    EmptyView()
                }
            } else if store.section == .search, store.searchQuery.isEmpty {
                YouTubeEmptyState(
                    systemImage: "magnifyingglass",
                    title: L("Search YouTube"),
                    message: L("Find videos, channels and playlists. Use the search field above or pick a suggestion.")
                )
            } else {
                YouTubePageContentView(
                    page: store.currentPage,
                    phase: store.currentPhase,
                    isLoadingMore: store.isLoadingMore,
                    paginationError: store.paginationError,
                    showsHero: false,
                    usesGrid: true,
                    onRetry: retry,
                    onLoadMore: loadMore,
                    onOpen: onOpen,
                    focusScopeID: focusScopeID
                )
            }
        }
    }

    private var focusScopeID: String {
        switch store.section {
        case .home: return "home"
        case .explore: return "explore-\(store.exploreCategory.rawValue)"
        case .search: return "search-\(store.searchFilter.rawValue)"
        case .library: return "library"
        }
    }

    private func retry() {
        Task { await store.retry() }
    }

    private func loadMore() {
        Task { await store.loadMore() }
    }
}
