import SwiftUI
import YouTubeKit

struct YouTubeBrowserContentView: View {
    @Bindable var store: YouTubeStore
    let onOpen: (YouTubeDiscoveryItem) -> Void
    let onOpenItem: (Item) -> Void

    var body: some View {
        Group {
            if store.section == .home {
                LazyVStack(alignment: .leading, spacing: Theme.px(32)) {
                    YouTubeLocalHomeView(onOpen: onOpenItem, onOpenCollection: onOpen)
                    YouTubePageContentView(
                        page: store.homePage,
                        phase: store.homePhase,
                        isLoadingMore: store.isLoadingMore,
                        paginationError: store.paginationError,
                        showsHero: true,
                        usesGrid: false,
                        onRetry: retry,
                        onLoadMore: loadMore,
                        onOpen: onOpen
                    )
                }
            } else if store.section == .search, store.searchQuery.isEmpty {
                Text(L("Search for videos, channels and playlists."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Theme.px(24))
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
                    onOpen: onOpen
                )
            }
        }
    }

    private func retry() {
        Task { await store.retry() }
    }

    private func loadMore() {
        Task { await store.loadMore() }
    }
}
