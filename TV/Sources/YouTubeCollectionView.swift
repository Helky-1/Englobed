import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeCollectionView: View {
    let item: YouTubeDiscoveryItem

    @Environment(\.dismiss) private var dismiss
    @State private var rawPage: YouTubeCollectionPage?
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var detailItem: Item?
    @State private var selectedCollection: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @Bindable private var reachability = NetworkReachability.shared
    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?
    @Namespace private var collectionScope

    init(item: YouTubeDiscoveryItem) {
        self.item = item
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: "collection-\(item.id)"))
    }

    private static let client = YouTubeDiscoveryClient(
        localeProvider: appYouTubeInnerTubeLocaleProvider,
        popularTitle: L("Popular")
    )

    private var page: YouTubeCollectionPage? {
        rawPage.map {
            YouTubeLocalContentFilterPolicy.visible($0, filters: localData.contentFilters)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing) {
                header
                if page == nil {
                    collectionState
                } else if let page {
                    if !reachability.isOnline, !page.items.isEmpty {
                        EnglobedOfflineBanner(
                            message: L("You're offline. Check the network and try again."),
                            actionTitle: L("Try again"),
                            onAction: retryCollection
                        )
                    }
                    if page.items.isEmpty, !isLoading {
                        collectionState
                    }
                    LazyVStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                        ForEach(page.items) { entry in
                            YouTubeRow(
                                item: entry,
                                focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID)
                            ) {
                                open(entry)
                            }
                            .onAppear {
                                loadMoreIfNeeded(for: entry)
                            }
                        }
                    }
                    if page.nextContinuation != nil, !isLoadingMore {
                        loadMoreButton
                    }
                    if isLoadingMore {
                        loadingMoreView
                    }
                }
            }
            .youTubePagePadding()
            .defaultFocus($focusedItemID, restoredItemID ?? page?.items.first?.id)
            .onChange(of: focusedItemID) { _, newValue in
                YouTubeFocusCache.remember(newValue, for: "collection-\(item.id)")
            }
            .onChange(of: page?.items.map(\.id) ?? []) { _, ids in
                reconcile(ids)
            }
        }
        .background(EnglobedDesign.background)
        .focusScope(collectionScope)
        .task(id: item.id) {
            await loadCollection()
        }
        .onExitCommand {
            dismiss()
        }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $selectedCollection) { item in
            YouTubeCollectionView(item: item)
        }
        .youTubeItemMenu(
            play: play,
            openChannel: openCollection,
            showInfo: openInfo,
            removeWatchLater: removeWatchLater
        )
        .playFlow($choice)
    }

    private var header: some View {
        HeroHeader(
            eyebrow: kindLabel,
            title: displayTitle,
            metadata: displaySubtitle ?? "",
            summary: "",
            artworkURL: displayThumbnail.flatMap(URL.init(string:)),
            placeholderSystemImage: "list.and.film",
            actions: {
                if let page, !page.videos.isEmpty {
                    PrimaryPlayButton(label: L("Play all"), accessibilityLabel: L("Play all"), action: playAll)
                        .prefersDefaultFocus(true, in: collectionScope)
                }
                if let channelID {
                    YouTubeFollowButtonView(
                        channelID: channelID,
                        title: displayTitle,
                        thumbnailURL: displayThumbnail
                    )
                }
            }
        )
    }

    @ViewBuilder
    private var collectionState: some View {
        switch collectionPhase {
        case .content:
            EmptyView()
        case .loading:
            EnglobedSkeletonView(style: .row)
        case .empty:
            YouTubeEmptyState(
                systemImage: "list.and.film",
                title: L("No videos are available in this collection yet.")
            )
        case .error:
            YouTubeInlineErrorView(
                message: errorMessage ?? L("Something went wrong."),
                onRetry: retryCollection
            )
        case .offline:
            YouTubeInlineErrorView(
                message: L("You're offline. Check the network and try again."),
                onRetry: retryCollection
            )
        }
    }

    private var loadMoreButton: some View {
        YouTubeRoadmapActionPill(
            title: L("Load more"),
            id: "load-more-\(item.id)",
            action: loadMoreFromButton
        )
    }

    private var loadingMoreView: some View {
        EnglobedSkeletonView(style: .row)
            .frame(maxWidth: .infinity)
            .padding(.vertical, EnglobedDesign.space24)
    }

    private var displayTitle: String {
        page?.title ?? item.title
    }

    private var displaySubtitle: String? {
        page?.subtitle ?? item.subtitle
    }

    private var displayThumbnail: String? {
        page?.thumbnailURL ?? item.thumbnailURL
    }

    private var channelID: YouTubeChannelID? {
        guard case .channel(let collection) = item else { return nil }
        return YouTubeChannelID(collection.id) ?? YouTubeChannelID(collection.browseID)
    }

    private var kindLabel: String {
        switch item {
        case .video: return L("Video")
        case .channel: return L("Channel")
        case .playlist: return L("Playlist")
        }
    }

    private var collectionPhase: ContentPhase {
        ContentPhaseResolver.resolve(
            isOffline: !reachability.isOnline,
            hasContent: false,
            isLoading: isLoading,
            hasError: errorMessage != nil
        )
    }

    private func reconcile(_ ids: [String]) {
        let next = YouTubeFocusCache.reconciled(
            focusedID: focusedItemID,
            restoredID: restoredItemID,
            visibleIDs: ids
        )
        if next.focused != focusedItemID { focusedItemID = next.focused }
        if next.restored != restoredItemID { restoredItemID = next.restored }
        YouTubeFocusCache.remember(next.restored, for: "collection-\(item.id)")
    }

    private func retryCollection() {
        Task { await loadCollection() }
    }

    private func loadCollection() async {
        guard let collection = item.collection else {
            errorMessage = L("YouTube discovery is unavailable. Try again later.")
            isLoading = false
            return
        }
        isLoading = true
        errorMessage = nil
        rawPage = nil
        await localData.load()
        do {
            let loaded = try await Self.client.collection(
                browseID: collection.browseID,
                title: collection.title,
                subtitle: collection.subtitle,
                thumbnailURL: collection.thumbnailURL
            )
            guard !Task.isCancelled else { return }
            rawPage = loaded
            isLoading = false
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = YouTubeDiscoveryErrorMessage.text(for: error)
            isLoading = false
        }
    }

    private func loadMoreIfNeeded(for entry: YouTubeDiscoveryItem) {
        guard entry.id == page?.items.last?.id else { return }
        Task { await loadMore() }
    }

    private func loadMoreFromButton() {
        Task { await loadMore() }
    }

    private func loadMore() async {
        guard let currentPage = rawPage,
              let collection = item.collection,
              let continuation = currentPage.nextContinuation,
              !isLoadingMore else {
            return
        }
        isLoadingMore = true
        await localData.load()
        defer { isLoadingMore = false }
        do {
            let loaded = try await Self.client.collection(
                browseID: collection.browseID,
                title: collection.title,
                subtitle: collection.subtitle,
                thumbnailURL: collection.thumbnailURL,
                continuation: continuation
            )
            guard !Task.isCancelled else { return }
            rawPage = currentPage.appending(loaded)
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = YouTubeDiscoveryErrorMessage.text(for: error)
        }
    }

    private func open(_ entry: YouTubeDiscoveryItem) {
        if let video = entry.video {
            play(YouTubeItemBridge.item(for: video), startMs: nil)
        } else {
            openCollection(entry)
        }
    }

    private func play(_ item: Item, startMs: Double?) {
        choice = YouTubePlayChoice.make(for: item, startMs: startMs)
    }

    private func openCollection(_ item: YouTubeDiscoveryItem) {
        selectedCollection = item
    }

    private func openInfo(_ item: Item) {
        detailItem = item
    }

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        _ = localData.removeWatchLater(videoID)
    }

    private func playAll() {
        guard let videos = page?.videos else { return }
        let items = YouTubeItemBridge.items(for: videos)
        guard let first = items.first else { return }
        var version = VersionChoice(item: first, startMs: nil, mode: .straight)
        version.queue = Array(items.dropFirst())
        version.rememberYouTubeRecent = true
        version.recordYouTubeHistory = true
        choice = version
    }
}
