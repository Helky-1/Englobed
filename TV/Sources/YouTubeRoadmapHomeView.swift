import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeRoadmapHomeView: View {
    @Bindable var store: YouTubeStore
    let onOpen: (YouTubeDiscoveryItem) -> Void
    let onOpenItem: (Item) -> Void
    let onExplore: () -> Void
    let onSearch: () -> Void
    let focusNamespace: Namespace.ID

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var subscriptionsStore = YouTubeSubscriptionsFeedStore()
    @State private var relatedStore = YouTubeRelatedHistoryStore()
    @State private var showHistory = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isShellPlaceActive) private var isActive

    var body: some View {
        LazyVStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            localState
            if localData.isLoaded, !localData.loadFailed {
                if !resumableEntries.isEmpty {
                    YouTubeResumeSectionView(
                        entries: resumableEntries,
                        hasHistory: !localData.history.isEmpty,
                        onOpen: onOpenItem,
                        onShowHistory: { showHistory = true },
                        focusScopeID: "home-resume",
                        presentation: .roadmap,
                        focusNamespace: focusNamespace
                    )
                }
                if shouldShowSubscriptionsRail {
                    YouTubeSubscriptionsSectionView(
                        store: subscriptionsStore,
                        subscriptions: localData.subscriptions,
                        onOpen: onOpenItem,
                        onOpenCollection: onOpen,
                        presentation: .roadmap,
                        showsChannelCards: false
                    )
                }
                if shouldShowRelatedRail {
                    YouTubeRelatedHistorySectionView(
                        store: relatedStore,
                        historyIDs: historyIDs,
                        onOpen: onOpenItem,
                        focusScopeID: "home-related-history"
                    )
                }
            }
            remoteContent
            if localData.isLoaded, !localData.loadFailed, !localData.watchLater.isEmpty {
                YouTubeWatchLaterSectionView(
                    entries: localData.watchLater,
                    onOpen: onOpenItem,
                    onRemove: removeWatchLater,
                    presentation: .roadmap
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
        .task(id: "\(historyIDs.first?.rawValue ?? "")|\(isActive)") {
            guard isActive else { return }
            await relatedStore.load(for: historyIDs)
        }
        .task(id: "\(store.homePage?.items.map(\.id) ?? [])|\(isActive)") {
            await prefetchHomeImages()
        }
        .fullScreenCover(isPresented: $showHistory) {
            YouTubeHistoryView(entries: localData.history)
        }
    }

    @ViewBuilder
    private var localState: some View {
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
            EmptyView()
        }
    }

    @ViewBuilder
    private var remoteContent: some View {
        if shouldShowEmptyHome {
            emptyActions
        } else if store.homePage?.isEmpty == false {
            pageContent
        } else {
            switch store.homePhase {
            case .idle, .loading:
                loadingContent
            case .loaded:
                EmptyView()
            case .failed(let message):
                VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
                    YouTubeInlineErrorView(message: message, onRetry: retry)
                    if shouldShowHomeActionsWithError {
                        emptyActions
                    }
                }
            }
        }
    }

    private var pageContent: some View {
        YouTubePageContentView(
            page: store.homePage,
            phase: store.homePhase,
            isLoadingMore: store.isLoadingMore,
            paginationError: store.paginationError,
            showsHero: true,
            usesGrid: false,
            onRetry: retry,
            onLoadMore: loadMore,
            onOpen: onOpen,
            focusScopeID: "home-for-you",
            sectionTitle: L("For you"),
            presentation: .roadmap
        )
    }

    private var loadingContent: some View {
        YouTubePageContentView(
            page: nil,
            phase: .loading,
            isLoadingMore: false,
            paginationError: nil,
            showsHero: false,
            usesGrid: false,
            onRetry: retry,
            onLoadMore: loadMore,
            onOpen: onOpen,
            focusScopeID: "home-for-you",
            presentation: .roadmap
        )
    }

    private var emptyActions: some View {
        YouTubeRoadmapHomeEmptyView(
            onExplore: onExplore,
            onSearch: onSearch,
            focusNamespace: focusNamespace
        )
    }

    private var resumableEntries: [YouTubeLocalHistoryEntry] {
        Array(localData.history.filter {
            guard let progress = $0.progress else { return false }
            return YouTubeProgressPolicy.resumeMs(for: progress) != nil
        }.prefix(12))
    }

    private var historyIDs: [YouTubeVideoID] {
        localData.history.map(\.videoID)
    }

    private var shouldShowSubscriptionsRail: Bool {
        guard !localData.subscriptions.isEmpty else { return false }
        if !subscriptionsStore.videos.isEmpty { return true }
        if case .idle = subscriptionsStore.phase { return true }
        if case .loading = subscriptionsStore.phase { return true }
        if case .failed = subscriptionsStore.phase { return true }
        return false
    }

    private var shouldShowRelatedRail: Bool {
        guard !historyIDs.isEmpty else { return false }
        if !relatedStore.videos.isEmpty { return true }
        if case .idle = relatedStore.phase { return true }
        if case .loading = relatedStore.phase { return true }
        if case .failed = relatedStore.phase { return true }
        return false
    }

    private var hasVisibleLocalContent: Bool {
        !resumableEntries.isEmpty
            || shouldShowSubscriptionsRail
            || shouldShowRelatedRail
            || !localData.watchLater.isEmpty
    }

    private var shouldShowEmptyHome: Bool {
        guard localData.isLoaded, !localData.loadFailed else { return false }
        guard !hasVisibleLocalContent, store.homePage?.isEmpty != false else { return false }
        return store.homePhase == .loaded
    }

    private var shouldShowHomeActionsWithError: Bool {
        guard localData.isLoaded, !localData.loadFailed else { return false }
        guard !hasVisibleLocalContent, store.homePage?.isEmpty != false else { return false }
        if case .failed = store.homePhase { return true }
        return false
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        _ = localData.removeWatchLater(videoID)
    }

    private func retry() {
        Task { await store.retry() }
    }

    private func loadMore() {
        Task { await store.loadMore() }
    }

    private func prefetchHomeImages() async {
        guard isActive, let page = store.homePage else { return }
        let urls = page.items.prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        let pixelSize = ImageMemoryCache.maxPixelSize(for: YouTubeCard.size, scale: displayScale)
        await ImageMemoryCache.prefetch(urls, maxConcurrent: 4, maxPixelSize: pixelSize)
    }
}

struct YouTubeRoadmapHomeEmptyView: View {
    let onExplore: () -> Void
    let onSearch: () -> Void
    let focusNamespace: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            YouTubeEmptyState(
                systemImage: "play.rectangle",
                title: L("No YouTube recommendations yet.")
            )
            HStack(spacing: MediaTheme.contentSpacing) {
                Button(L("Explore"), action: onExplore)
                    .buttonStyle(MediaButtonStyle(kind: .primary))
                    .youTubeDefaultFocus(true, namespace: focusNamespace)
                Button(L("Search"), action: onSearch)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
        }
        .focusSection()
    }
}
