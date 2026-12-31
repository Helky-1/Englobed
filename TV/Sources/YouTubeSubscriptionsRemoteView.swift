import SwiftUI
import YouTubeKit

struct YouTubeSubscriptionsRemoteView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let onOpen: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            switch store.phase {
            case .idle, .loading:
                SkeletonRow(title: L("New from your channels"), wide: true)
                    .englobedLoadingAccessibility(Text(L("Loading new videos…")))
            case .failed(let message):
                VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                    sectionTitle
                    YouTubeInlineErrorView(
                        message: message,
                        onRetry: retry
                    )
                }
            case .loaded:
                if store.videos.isEmpty {
                    VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                        sectionTitle
                        YouTubeEmptyState(
                            systemImage: "play.rectangle",
                            title: L("No new videos from your channels yet.")
                        )
                    }
                } else {
                    YouTubeShelfRow(
                        shelf: remoteShelf,
                        onOpen: open
                    )
                }
            }
            if let partialError = store.partialError, !store.videos.isEmpty {
                YouTubeInlineErrorView(
                    message: partialError,
                    onRetry: retry
                )
            }
        }
        .focusSection()
    }

    private var sectionTitle: some View {
        Text(L("New from your channels"))
            .font(EnglobedDesign.font(.headline, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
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
