import SwiftUI
import YouTubeKit

struct YouTubeSubscriptionsRemoteView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let onOpen: (Item) -> Void
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            switch store.phase {
            case .idle, .loading:
                SkeletonRow(title: L("New from your channels"), wide: true)
                    .accessibilityLabel(Text(L("Loading new videos…")))
            case .failed(let message):
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    sectionTitle
                    YouTubeInlineErrorView(
                        message: message,
                        onRetry: retry,
                        presentation: .roadmap
                    )
                }
            case .loaded:
                if store.videos.isEmpty {
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                        sectionTitle
                        YouTubeEmptyState(
                            systemImage: "play.rectangle",
                            title: L("No new videos from your channels yet."),
                            presentation: .roadmap
                        )
                    }
                } else {
                    YouTubeShelfRow(
                        shelf: remoteShelf,
                        onOpen: open,
                        presentation: presentation
                    )
                }
            }
            if let partialError = store.partialError, !store.videos.isEmpty {
                YouTubeInlineErrorView(
                    message: partialError,
                    onRetry: retry,
                    presentation: .roadmap
                )
            }
        }
        .focusSection()
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            switch store.phase {
            case .idle, .loading:
                MediaLoadingView(kind: .videoRow)
                    .accessibilityLabel(Text(L("Loading new videos…")))
            case .failed(let message):
                YouTubeInlineErrorView(message: message, onRetry: retry)
            case .loaded:
                if store.videos.isEmpty {
                    MediaEmptyStateView(
                        systemImage: "play.rectangle",
                        title: L("No new videos from your channels yet.")
                    )
                } else {
                    YouTubeShelfRow(
                        shelf: remoteShelf,
                        onOpen: open,
                        presentation: presentation
                    )
                }
            }
            if let partialError = store.partialError, !store.videos.isEmpty {
                YouTubeInlineErrorView(message: partialError, onRetry: retry)
            }
        }
        .focusSection()
    }

    private var sectionTitle: some View {
        Text(L("New from your channels"))
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
    }

    private var remoteShelf: YouTubeDiscoveryShelf {
        YouTubeDiscoveryShelf(
            id: "subscriptions-feed",
            title: L("New from your channels"),
            items: store.videos.map(YouTubeDiscoveryItem.video)
        )
    }

    private func retry() {
        Task { await store.load(force: true) }
    }

    private func open(_ item: YouTubeDiscoveryItem) {
        guard let video = item.video else { return }
        onOpen(YouTubeItemBridge.item(for: video))
    }
}
