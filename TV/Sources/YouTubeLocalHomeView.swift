import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeLocalHomeView<Content: View>: View {
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void
    let hidesEmptySections: Bool
    @ViewBuilder let additionalContent: Content

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var subscriptionsStore = YouTubeSubscriptionsFeedStore()
    @State private var showHistory = false
    @Environment(\.isShellPlaceActive) private var isActive

    init(
        onOpen: @escaping (Item) -> Void,
        onOpenCollection: @escaping (YouTubeDiscoveryItem) -> Void,
        hidesEmptySections: Bool = true,
        @ViewBuilder additionalContent: () -> Content
    ) {
        self.onOpen = onOpen
        self.onOpenCollection = onOpenCollection
        self.hidesEmptySections = hidesEmptySections
        self.additionalContent = additionalContent()
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false
                )
            } else if !localData.isLoaded {
                EnglobedSkeletonView(style: .row)
                    .englobedLoadingAccessibility(Text(L("Loading local data…")))
            } else if !resumableEntries.isEmpty || (!hidesEmptySections && !visibleHistory.isEmpty) {
                YouTubeResumeSectionView(
                    entries: resumableEntries,
                    hasHistory: true,
                    onOpen: onOpen,
                    onShowHistory: { showHistory = true }
                )
            }
            additionalContent
            if localData.isLoaded, !localData.loadFailed {
                if !visibleSubscriptions.isEmpty || !hidesEmptySections {
                    YouTubeSubscriptionsSectionView(
                        store: subscriptionsStore,
                        subscriptions: visibleSubscriptions,
                        onOpen: onOpen,
                        onOpenCollection: onOpenCollection,
                        hasHiddenSubscriptions: !localData.subscriptions.isEmpty
                    )
                }
                if !visibleWatchLater.isEmpty || !hidesEmptySections {
                    YouTubeWatchLaterSectionView(
                        entries: visibleWatchLater,
                        onOpen: onOpen
                    )
                }
            }
        }
        .task(id: isActive) {
            guard isActive else { return }
            await localData.load()
        }
        .task(id: visibleSubscriptions.map(\.id)) {
            await subscriptionsStore.load()
        }
        .fullScreenCover(isPresented: $showHistory) {
            YouTubeHistoryView(entries: visibleHistory)
        }
    }

    private var visibleHistory: [YouTubeLocalHistoryEntry] {
        YouTubeLocalContentFilterPolicy.visible(
            localData.history,
            filters: localData.contentFilters
        ) { $0.metadata }
    }

    private var visibleWatchLater: [YouTubeLocalWatchLaterEntry] {
        YouTubeLocalContentFilterPolicy.visible(
            localData.watchLater,
            filters: localData.contentFilters
        ) { $0.metadata }
    }

    private var visibleSubscriptions: [YouTubeLocalSubscription] {
        YouTubeLocalContentFilterPolicy.visible(
            channels: localData.subscriptions,
            filters: localData.contentFilters
        )
    }

    private var resumableEntries: [YouTubeLocalHistoryEntry] {
        Array(visibleHistory.filter {
            guard let progress = $0.progress else { return false }
            return YouTubeProgressPolicy.resumeMs(for: progress) != nil
        }.prefix(12))
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }
}
