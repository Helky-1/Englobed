import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeSubscriptionsPageView: View {
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void
    var presentation: YouTubePresentationMode = .legacy

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var subscriptionsStore = YouTubeSubscriptionsFeedStore()
    @Environment(\.isShellPlaceActive) private var isActive

    var body: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false
                )
            } else if !localData.isLoaded {
                MediaLoadingView(kind: .videoRow)
                    .accessibilityLabel(Text(L("Loading local data…")))
            } else {
                YouTubeSubscriptionsSectionView(
                    store: subscriptionsStore,
                    subscriptions: localData.subscriptions,
                    onOpen: onOpen,
                    onOpenCollection: onOpenCollection,
                    presentation: presentation
                )
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await localData.load()
        }
        .task(id: "\(localData.subscriptions.map(\.id))|\(isActive)") {
            guard isActive else { return }
            await subscriptionsStore.load()
        }
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }
}
