import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeLocalHomeView: View {
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var subscriptionsStore = YouTubeSubscriptionsFeedStore()
    @State private var showHistory = false

    var body: some View {
        LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false
                )
            } else if !localData.isLoaded {
                HStack(spacing: Theme.px(12)) {
                    ProgressView()
                    Text(L("Loading local data…"))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                }
            } else {
                if !localData.history.isEmpty {
                    YouTubeResumeSectionView(
                        entries: resumableEntries,
                        hasHistory: true,
                        onOpen: onOpen,
                        onShowHistory: { showHistory = true }
                    )
                }
                YouTubeSubscriptionsSectionView(
                    store: subscriptionsStore,
                    subscriptions: localData.subscriptions,
                    onOpen: onOpen,
                    onOpenCollection: onOpenCollection
                )
                YouTubeWatchLaterSectionView(
                    entries: localData.watchLater,
                    onOpen: onOpen,
                    onRemove: removeWatchLater
                )
            }
        }
        .task {
            await localData.load()
        }
        .task(id: localData.subscriptions.map(\.id)) {
            await subscriptionsStore.load()
        }
        .fullScreenCover(isPresented: $showHistory) {
            YouTubeHistoryView(entries: localData.history)
        }
    }

    private var resumableEntries: [YouTubeLocalHistoryEntry] {
        Array(localData.history.filter {
            guard let progress = $0.progress else { return false }
            return YouTubeProgressPolicy.resumeMs(for: progress) != nil
        }.prefix(12))
    }

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        _ = localData.removeWatchLater(videoID)
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }
}
