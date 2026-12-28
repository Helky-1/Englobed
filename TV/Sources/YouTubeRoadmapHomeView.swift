import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeRoadmapHomeView: View {
    @Bindable var store: YouTubeStore
    let onOpen: (YouTubeDiscoveryItem) -> Void
    let onOpenItem: (Item) -> Void
    let onInfo: (Item) -> Void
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
        LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
            localState
            if localData.isLoaded, !localData.loadFailed {
                if let heroEntry {
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                        YouTubeResumeHeroView(
                            entry: heroEntry,
                            onOpen: onOpenItem,
                            onInfo: onInfo,
                            focusNamespace: focusNamespace
                        )
                        if !visibleHistory.isEmpty {
                            YouTubeRoadmapActionPill(
                                title: L("View history"),
                                id: "home-history",
                                action: { showHistory = true }
                            )
                        }
                    }
                }
                if shouldShowSubscriptionsRail {
                    YouTubeSubscriptionsSectionView(
                        store: subscriptionsStore,
                        subscriptions: visibleSubscriptions,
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
            if localData.isLoaded, !localData.loadFailed, !visibleWatchLater.isEmpty {
                YouTubeWatchLaterSectionView(
                    entries: visibleWatchLater,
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
        .task(id: "\(visibleSubscriptions.map(\.id))|\(isActive)") {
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
            YouTubeHistoryView(entries: visibleHistory)
        }
    }

    @ViewBuilder
    private var localState: some View {
        if localData.loadFailed {
            YouTubeInlineErrorView(
                message: L("Local data couldn't be loaded."),
                onRetry: retryLocalData,
                showsOfflineState: false,
                presentation: .roadmap
            )
        } else if !localData.isLoaded {
            EnglobedSkeletonView(style: .hero)
                .accessibilityLabel(Text(L("Loading local data…")))
        } else {
            EmptyView()
        }
    }

    @ViewBuilder
    private var remoteContent: some View {
        if shouldShowEmptyHome {
            emptyActions
        } else if store.homePage?.isEmpty == false || store.homePage?.nextContinuation != nil {
            pageContent
        } else {
            switch store.homePhase {
            case .idle, .loading:
                loadingContent
            case .loaded:
                EmptyView()
            case .failed(let message):
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.rowSpacing) {
                    YouTubeInlineErrorView(
                        message: message,
                        onRetry: retry,
                        presentation: .roadmap
                    )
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
            showsHero: resumableEntries.isEmpty,
            usesGrid: false,
            onRetry: retry,
            onLoadMore: loadMore,
            onOpen: onOpen,
            focusScopeID: "home-for-you",
            sectionTitle: L("For you"),
            presentation: .roadmap,
            focusNamespace: focusNamespace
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
            presentation: .roadmap,
            focusNamespace: focusNamespace
        )
    }

    private var emptyActions: some View {
        YouTubeRoadmapHomeEmptyView(
            onExplore: onExplore,
            onSearch: onSearch
        )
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

    private var heroEntry: YouTubeLocalHistoryEntry? {
        let restoredID = YouTubeFocusCache.id(for: "home-resume")
        return resumableEntries.first { $0.id == restoredID } ?? resumableEntries.first
    }

    private var historyIDs: [YouTubeVideoID] {
        visibleHistory.map(\.videoID)
    }

    private var shouldShowSubscriptionsRail: Bool {
        guard !visibleSubscriptions.isEmpty else { return false }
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
            || !visibleWatchLater.isEmpty
    }

    private var shouldShowEmptyHome: Bool {
        guard localData.isLoaded, !localData.loadFailed else { return false }
        guard !hasVisibleLocalContent,
              store.homePage?.isEmpty != false,
              store.homePage?.nextContinuation == nil else { return false }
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
        let pixelSize = ImageMemoryCache.maxPixelSize(for: YouTubeCard.roadmapSize, scale: displayScale)
        await ImageMemoryCache.prefetch(urls, maxConcurrent: 4, maxPixelSize: pixelSize)
    }
}

struct YouTubeRoadmapHomeEmptyView: View {
    let onExplore: () -> Void
    let onSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            YouTubeEmptyState(
                systemImage: "play.rectangle",
                title: L("No YouTube recommendations yet."),
                presentation: .roadmap
            )
            SectionPills(
                items: [
                    SectionPills.Item(id: "explore", title: L("Explore")),
                    SectionPills.Item(id: "search", title: L("Search"))
                ],
                selectedID: nil,
                defaultFocusID: "explore",
                onSelect: { id in
                    if id == "explore" {
                        onExplore()
                    } else {
                        onSearch()
                    }
                }
            )
        }
        .focusSection()
    }
}
