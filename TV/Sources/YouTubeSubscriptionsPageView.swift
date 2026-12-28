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
        VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing(for: presentation)) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false,
                    presentation: presentation
                )
            } else if !localData.isLoaded {
                loadingView
            } else {
                YouTubeSubscriptionsSectionView(
                    store: subscriptionsStore,
                    subscriptions: visibleSubscriptions,
                    onOpen: onOpen,
                    onOpenCollection: onOpenCollection,
                    presentation: presentation,
                    hasHiddenSubscriptions: !localData.subscriptions.isEmpty
                )
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await localData.load()
        }
        .task(id: "\(visibleSubscriptions.map(\.id))|\(isActive)") {
            guard isActive else { return }
            await subscriptionsStore.load()
        }
    }

    @ViewBuilder
    private var loadingView: some View {
        if presentation == .roadmap {
            EnglobedSkeletonView(style: .row)
                .accessibilityLabel(Text(L("Loading local data…")))
        } else {
            MediaLoadingView(kind: .videoRow)
                .accessibilityLabel(Text(L("Loading local data…")))
        }
    }

    private var visibleSubscriptions: [YouTubeLocalSubscription] {
        YouTubeLocalContentFilterPolicy.visible(
            channels: localData.subscriptions,
            filters: localData.contentFilters
        )
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }
}
