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
    var focusScopeID = "youtube"
    var sectionTitle: String? = nil

    @Bindable private var reachability = NetworkReachability.shared

    var body: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing) {
            if let page, !page.isEmpty {
                if let errorMessage {
                    YouTubeInlineErrorView(message: errorMessage, onRetry: onRetry)
                }
                if showsHero, let first = page.items.first {
                    YouTubeHeroView(item: first) {
                        onOpen(first)
                    }
                }
                if let sectionTitle {
                    Text(sectionTitle)
                        .font(Theme.font(Theme.xl, .semibold))
                }
                if usesGrid {
                    YouTubeDiscoveryGrid(
                        items: page.items,
                        onOpen: onOpen,
                        onLoadMore: onLoadMore,
                        focusScopeID: "\(focusScopeID):grid"
                    )
                } else {
                    ForEach(visibleShelves) { shelf in
                        YouTubeShelfRow(
                            shelf: shelf,
                            onOpen: onOpen,
                            onLoadMore: shelf.id == visibleShelves.last?.id ? onLoadMore : nil,
                            focusScopeID: "\(focusScopeID):shelf:\(shelf.id)"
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

    private var visibleShelves: [YouTubeDiscoveryShelf] {
        page?.shelves.filter { !$0.items.isEmpty } ?? []
    }

    private var errorMessage: String? {
        if case .failed(let message) = phase {
            return message
        }
        return nil
    }

    private var contentPhase: ContentPhase {
        switch phase {
        case .idle, .loading:
            return resolvedContentPhase(isLoading: true, hasError: false)
        case .loaded:
            return resolvedContentPhase(isLoading: false, hasError: false)
        case .failed:
            return resolvedContentPhase(isLoading: false, hasError: true)
        }
    }

    private func resolvedContentPhase(isLoading: Bool, hasError: Bool) -> ContentPhase {
        ContentPhaseResolver.resolve(
            isOffline: !reachability.isOnline,
            hasContent: false,
            isLoading: isLoading,
            hasError: hasError
        )
    }
}
