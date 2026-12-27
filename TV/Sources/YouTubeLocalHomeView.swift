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
        LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false
                )
            } else if !localData.isLoaded {
                MediaLoadingView(kind: .videoRow)
                    .accessibilityLabel(Text(L("Loading local data…")))
            } else if !resumableEntries.isEmpty || (!hidesEmptySections && !localData.history.isEmpty) {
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
                if !localData.subscriptions.isEmpty || !hidesEmptySections {
                    YouTubeSubscriptionsSectionView(
                        store: subscriptionsStore,
                        subscriptions: localData.subscriptions,
                        onOpen: onOpen,
                        onOpenCollection: onOpenCollection,
                        presentation: presentation
                    )
                }
                if !localData.watchLater.isEmpty || !hidesEmptySections {
                    YouTubeWatchLaterSectionView(
                        entries: localData.watchLater,
                        onOpen: onOpen,
                        onRemove: removeWatchLater,
                        presentation: presentation
                    )
                }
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
