import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeLocalHomeView<Content: View>: View {
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void
    let hidesEmptySections: Bool
    let presentation: YouTubePresentationMode
    @ViewBuilder let additionalContent: Content

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var subscriptionsStore = YouTubeSubscriptionsFeedStore()
    @State private var showHistory = false

    init(
        onOpen: @escaping (Item) -> Void,
        onOpenCollection: @escaping (YouTubeDiscoveryItem) -> Void,
        hidesEmptySections: Bool = true,
        presentation: YouTubePresentationMode = .legacy,
        @ViewBuilder additionalContent: () -> Content
    ) {
        self.onOpen = onOpen
        self.onOpenCollection = onOpenCollection
        self.hidesEmptySections = hidesEmptySections
        self.presentation = presentation
        self.additionalContent = additionalContent()
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing(for: presentation)) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false,
                    presentation: presentation
                )
            } else if !localData.isLoaded {
                loadingView
            } else if !resumableEntries.isEmpty || (!hidesEmptySections && !visibleHistory.isEmpty) {
                YouTubeResumeSectionView(
                    entries: resumableEntries,
                    hasHistory: true,
                    onOpen: onOpen,
                    onShowHistory: { showHistory = true },
                    presentation: presentation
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
                        presentation: presentation,
                        hasHiddenSubscriptions: !localData.subscriptions.isEmpty
                    )
                }
                if !visibleWatchLater.isEmpty || !hidesEmptySections {
                    YouTubeWatchLaterSectionView(
                        entries: visibleWatchLater,
                        onOpen: onOpen,
                        onRemove: removeWatchLater,
                        presentation: presentation
                    )
                }
            }
        }
        .task(id: presentation) {
            await localData.load()
        }
        .task(id: visibleSubscriptions.map(\.id)) {
            await subscriptionsStore.load()
        }
        .fullScreenCover(isPresented: $showHistory) {
            YouTubeHistoryView(entries: visibleHistory)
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

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        _ = localData.removeWatchLater(videoID)
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }
}
