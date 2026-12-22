import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubePageContentView: View {
    let page: YouTubeDiscoveryPage?
    let phase: YouTubeLoadPhase
    let isLoadingMore: Bool
    let paginationError: String?
    let showsHero: Bool
    let usesGrid: Bool
    let onRetry: () -> Void
    let onLoadMore: () -> Void
    let onOpen: (YouTubeDiscoveryItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(24)) {
            if let page, !page.isEmpty {
                if let errorMessage {
                    YouTubeInlineErrorView(message: errorMessage, onRetry: onRetry)
                }
                if showsHero, let first = page.items.first {
                    YouTubeHeroView(item: first) {
                        onOpen(first)
                    }
                }
                if usesGrid {
                    YouTubeDiscoveryGrid(
                        items: page.items,
                        onOpen: onOpen,
                        onLoadMore: onLoadMore
                    )
                } else {
                    ForEach(page.shelves) { shelf in
                        YouTubeShelfRow(
                            shelf: shelf,
                            onOpen: onOpen,
                            onLoadMore: shelf.id == page.shelves.last?.id ? onLoadMore : nil
                        )
                    }
                }
                if page.nextContinuation != nil, !isLoadingMore {
                    Button(L("Load more"), action: onLoadMore)
                        .buttonStyle(SoftPillStyle())
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.px(8))
                }
                if let paginationError {
                    YouTubeInlineErrorView(message: paginationError, onRetry: onLoadMore)
                }
            } else {
                ContentStateView(
                    phase: contentPhase,
                    errorMessage: errorMessage,
                    emptyMessage: L("No YouTube recommendations yet."),
                    onRetry: onRetry,
                    skeletonStyle: .wide
                ) {
                    EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private var errorMessage: String? {
        if case .failed(let message) = phase {
            return message
        }
        return nil
    }

    private var contentPhase: ContentPhase {
        switch phase {
        case .idle, .loading: return .loading
        case .loaded: return .empty
        case .failed: return .error
        }
    }
}
