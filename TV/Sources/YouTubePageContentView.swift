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
    var presentation: YouTubePresentationMode = .legacy
    var focusNamespace: Namespace.ID? = nil

    @Bindable private var reachability = NetworkReachability.shared

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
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
                        onRetry: onRetry,
                        presentation: .roadmap
                    )
                }
                if showsHero, let first = page.items.first {
                    YouTubeHeroView(item: first, presentation: .roadmap, focusNamespace: focusNamespace) {
                        onOpen(first)
                    }
                }
                if let sectionTitle {
                    Text(sectionTitle)
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if usesGrid {
                    YouTubeDiscoveryGrid(
                        items: page.items,
                        onOpen: onOpen,
                        onLoadMore: onLoadMore,
                        focusScopeID: "\(focusScopeID):grid",
                        presentation: presentation
                    )
                } else {
                    ForEach(visibleShelves) { shelf in
                        YouTubeShelfRow(
                            shelf: shelf,
                            onOpen: onOpen,
                            onLoadMore: shelf.id == visibleShelves.last?.id ? onLoadMore : nil,
                            focusScopeID: "\(focusScopeID):shelf:\(shelf.id)",
                            presentation: presentation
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
                    onRetry: onLoadMore,
                    presentation: .roadmap
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing) {
            if let page, !page.isEmpty {
                if let errorMessage {
                    YouTubeInlineErrorView(message: errorMessage, onRetry: onRetry)
                }
                if showsHero, let first = page.items.first {
                    YouTubeHeroView(item: first, presentation: presentation, focusNamespace: focusNamespace) {
                        onOpen(first)
                    }
                }
                if let sectionTitle {
                    Text(sectionTitle)
                        .font(EnglobedTheme.Design.font(.headline, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                }
                if usesGrid {
                    YouTubeDiscoveryGrid(
                        items: page.items,
                        onOpen: onOpen,
                        onLoadMore: onLoadMore,
                        focusScopeID: "\(focusScopeID):grid",
                        presentation: presentation
                    )
                } else {
                    ForEach(visibleShelves) { shelf in
                        YouTubeShelfRow(
                            shelf: shelf,
                            onOpen: onOpen,
                            onLoadMore: shelf.id == visibleShelves.last?.id ? onLoadMore : nil,
                            focusScopeID: "\(focusScopeID):shelf:\(shelf.id)",
                            presentation: presentation
                        )
                    }
                }
            } else {
                MediaContentStateView(
                    phase: contentPhase,
                    loadingKind: usesGrid ? .videoCard : .hero,
                    emptySystemImage: "play.rectangle",
                    emptyMessage: emptyMessage,
                    errorMessage: errorMessage,
                    onRetry: onRetry
                ) {
                    EmptyView()
                }
            }
            if page?.nextContinuation != nil, !isLoadingMore {
                Button(L("Load more"), action: onLoadMore)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if isLoadingMore {
                MediaLoadingView(kind: usesGrid ? .videoCard : .videoRow)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, EnglobedTheme.Design.space16)
            }
            if let paginationError {
                YouTubeInlineErrorView(message: paginationError, onRetry: onLoadMore)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    @ViewBuilder
    private var roadmapSkeleton: some View {
        if usesGrid {
            RefonteSkeletonGrid(shape: .video169, width: YouTubeCard.roadmapSize.width)
        } else if showsHero {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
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
                width: YouTubeCard.roadmapSize.width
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
