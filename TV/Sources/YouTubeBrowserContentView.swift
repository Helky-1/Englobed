import SwiftUI
import YouTubeKit

struct YouTubeBrowserContentView: View {
    @Bindable var store: YouTubeStore
    let onOpen: (YouTubeDiscoveryItem) -> Void

    var body: some View {
        Group {
            if store.section == .search, store.searchQuery.isEmpty {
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
                    showsHero: store.section == .home,
                    usesGrid: store.section != .home,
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
