import SwiftUI
import YouTubeKit

struct YouTubeSubscriptionsRemoteView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let onOpen: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            switch store.phase {
            case .idle, .loading:
                HStack(spacing: Theme.px(12)) {
                    ProgressView()
                    Text(L("Loading new videos…"))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                }
            case .failed(let message):
                YouTubeInlineErrorView(message: message, onRetry: retry)
            case .loaded:
                if store.videos.isEmpty {
                    Text(L("No new videos from your channels yet."))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                } else {
                    YouTubeShelfRow(shelf: remoteShelf, onOpen: open)
                }
            }
            if let partialError = store.partialError, !store.videos.isEmpty {
                YouTubeInlineErrorView(message: partialError, onRetry: retry)
            }
        }
        .focusSection()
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
