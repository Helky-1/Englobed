import SwiftUI
import YouTubeKit

struct YouTubeBrowserContentView: View {
    @Bindable var store: YouTubeStore
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isShellPlaceActive) private var isActive
    let onOpen: (YouTubeDiscoveryItem) -> Void
    let onOpenItem: (Item) -> Void
    var presentation: YouTubePresentationMode = .legacy
    var focusNamespace: Namespace.ID? = nil

    var body: some View {
        Group {
            if store.section == .home {
                LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing(for: presentation)) {
                    if let first = store.homePage?.items.first {
                        YouTubeHeroView(
                            item: first,
                            presentation: presentation,
                            focusNamespace: focusNamespace
                        ) {
                            onOpen(first)
                        }
                    }
                    YouTubeLocalHomeView(
                        onOpen: onOpenItem,
                        onOpenCollection: onOpen,
                        presentation: presentation
                    ) {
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
                            sectionTitle: L("For you"),
                            presentation: presentation,
                            focusNamespace: focusNamespace
                        )
                    }
                }
                .task(id: "\(store.homePage?.items.map(\.id) ?? [])|\(isActive)") {
                    await prefetchHomeImages()
                }
            } else if store.section == .subscriptions {
                YouTubeSubscriptionsPageView(
                    onOpen: onOpenItem,
                    onOpenCollection: onOpen,
                    presentation: presentation
                )
            } else if store.section == .library {
                YouTubeLocalHomeView(
                    onOpen: onOpenItem,
                    onOpenCollection: onOpen,
                    hidesEmptySections: false,
                    presentation: presentation
                ) {
                    EmptyView()
                }
            } else if store.section == .search, store.searchQuery.isEmpty {
                YouTubeEmptyState(
                    systemImage: "magnifyingglass",
                    title: L("Search YouTube"),
                    message: L("Find videos, channels and playlists. Use the search field above or pick a suggestion."),
                    presentation: presentation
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
                    focusScopeID: focusScopeID,
                    emptyMessage: store.section == .search
                        ? L("No result for this search.")
                        : L("No YouTube recommendations yet."),
                    presentation: presentation,
                    focusNamespace: focusNamespace
                )
            }
        }
        .focusSection()
    }

    private var focusScopeID: String {
        switch store.section {
        case .home: return "home"
        case .subscriptions: return "subscriptions"
        case .explore: return "explore-\(store.exploreCategory.rawValue)"
        case .search: return "search-\(store.searchFilter.rawValue)"
        case .library: return "library"
        }
    }

    private func prefetchHomeImages() async {
        guard isActive, let page = store.homePage else { return }
        let urls = page.items.prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        let pixelSize = ImageMemoryCache.maxPixelSize(
            for: presentation == .roadmap ? YouTubeCard.roadmapSize : YouTubeCard.size,
            scale: displayScale
        )
        await ImageMemoryCache.prefetch(urls, maxConcurrent: 4, maxPixelSize: pixelSize)
    }

    private func retry() {
        Task { await store.retry() }
    }

    private func loadMore() {
        Task { await store.loadMore() }
    }
}
