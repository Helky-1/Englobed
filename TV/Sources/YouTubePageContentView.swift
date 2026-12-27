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
                        .font(MediaTheme.font(.sectionTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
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
                if page.nextContinuation != nil, !isLoadingMore {
                    Button(L("Load more"), action: onLoadMore)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if isLoadingMore {
                    MediaLoadingView(kind: usesGrid ? .videoCard : .videoRow)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, MediaTheme.contentSpacing)
                }
                if let paginationError {
                    YouTubeInlineErrorView(message: paginationError, onRetry: onLoadMore)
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
