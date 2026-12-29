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
    var emptyMessage = L("No YouTube recommendations yet.")
    var focusNamespace: Namespace.ID? = nil

    @Bindable private var reachability = NetworkReachability.shared

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            if !reachability.isOnline, page?.isEmpty == false {
                EnglobedOfflineBanner(
                    message: L("You're offline. Check the network and try again."),
                    actionTitle: L("Try again"),
                    onAction: onRetry
                )
            }
            if let page, !page.isEmpty {
                if let errorMessage {
                    YouTubeInlineErrorView(
                        message: errorMessage,
                        onRetry: onRetry
                    )
                }
                if showsHero, let first = page.items.first {
                    YouTubeHeroView(item: first, focusNamespace: focusNamespace) {
                        onOpen(first)
                    }
                }
                if let sectionTitle {
                    Text(sectionTitle)
                        .font(EnglobedDesign.font(.headline, .bold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
            } else {
                EnglobedContentStateView(
                    phase: contentPhase,
                    emptyMessage: emptyMessage,
                    errorMessage: errorMessage ?? L("Something went wrong."),
                    offlineMessage: L("You're offline. Check the network and try again."),
                    retryTitle: L("Try again"),
                    onRetry: onRetry,
                    skeleton: { roadmapSkeleton },
                    content: { EmptyView() }
                )
            }
            if page?.nextContinuation != nil, !isLoadingMore {
                YouTubeRoadmapActionPill(title: L("Load more"), id: "load-more", action: onLoadMore)
            }
            if isLoadingMore {
                roadmapLoadingMore
            }
            if let paginationError {
                YouTubeInlineErrorView(
                    message: paginationError,
                    onRetry: onLoadMore
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    @ViewBuilder
    private var roadmapSkeleton: some View {
        if usesGrid {
            RefonteSkeletonGrid(shape: .video169, width: YouTubeCard.size.width)
        } else if showsHero {
            VStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                EnglobedSkeletonView(style: .hero)
                SkeletonRow(title: sectionTitle, wide: true)
            }
        } else {
            SkeletonRow(title: sectionTitle, wide: true)
        }
    }

    @ViewBuilder
    private var roadmapLoadingMore: some View {
        if usesGrid {
            RefonteSkeletonGrid(
                count: 4,
                shape: .video169,
                width: YouTubeCard.size.width
            )
        } else {
            SkeletonRow(title: nil, wide: true)
        }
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
