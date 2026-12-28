import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeCollectionView: View {
    let item: YouTubeDiscoveryItem

    @Environment(\.dismiss) private var dismiss
    @Environment(\.youTubePresentationMode) private var presentation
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
    private static let thumbnailSize = EnglobedTheme.Design.videoCardSize

    private var page: YouTubeCollectionPage? {
        rawPage.map {
            YouTubeLocalContentFilterPolicy.visible($0, filters: localData.contentFilters)
        }
    }

    var body: some View {
        presentationEdgeToEdge {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing(for: presentation)) {
                    if presentation == .roadmap {
                        roadmapHeader
                    } else {
                        legacyHeaderContent
                    }
                    if page == nil {
                        collectionState
                    } else if let page {
                        if presentation == .roadmap, !reachability.isOnline, !page.items.isEmpty {
                            EnglobedOfflineBanner(
                                message: L("You're offline. Check the network and try again."),
                                actionTitle: L("Try again"),
                                onAction: retryCollection
                            )
                        }
                        if presentation != .roadmap {
                            actions(for: page)
                        }
                        if page.items.isEmpty, !isLoading {
                            collectionState
                        }
                        LazyVStack(
                            alignment: .leading,
                            spacing: presentation == .roadmap
                                ? EnglobedTheme.Design.space24
                                : EnglobedTheme.Design.space24
                        ) {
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
                .youTubePagePadding(for: presentation)
                .defaultFocus($focusedItemID, restoredItemID ?? page?.items.first?.id)
                .onChange(of: focusedItemID) { _, newValue in
                    YouTubeFocusCache.remember(newValue, for: "collection-\(item.id)")
                }
                .onChange(of: page?.items.map(\.id) ?? []) { _, ids in
                    reconcile(ids)
                }
            }
        }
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
        .youTubeAdaptiveItemMenu(
            play: play,
            openChannel: openCollection,
            showInfo: openInfo,
            removeWatchLater: removeWatchLater
        )
        .playFlow($choice)
    }

    @ViewBuilder
    private func presentationEdgeToEdge<Content: View>(
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        if presentation == .roadmap {
            content().background(EnglobedTheme.Design.background)
        } else {
            content().mediaEdgeToEdge()
        }
    }

    private var legacyHeaderContent: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing) {
            Button {
                dismiss()
            } label: {
                Label(L("Back"), systemImage: "arrow.left")
            }
            .buttonStyle(MediaButtonStyle(kind: .secondary))
            .prefersDefaultFocus(page?.videos.isEmpty ?? true, in: collectionScope)
            header
            if let channelID {
                YouTubeFollowButtonView(
                    channelID: channelID,
                    title: displayTitle,
                    thumbnailURL: displayThumbnail
                )
            }
        }
    }

    private var roadmapHeader: some View {
        HeroHeader(
            eyebrow: kindLabel,
            title: displayTitle,
            metadata: displaySubtitle ?? "",
            summary: "",
            artworkURL: displayThumbnail.flatMap(URL.init(string:)),
            placeholderSystemImage: "list.and.film",
            actions: {
                if let page, !page.videos.isEmpty {
                    PrimaryPlayButton(accessibilityLabel: L("Play all"), action: playAll)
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
        if presentation == .roadmap {
            roadmapCollectionState
        } else {
            MediaContentStateView(
                phase: collectionPhase,
                loadingKind: .videoRow,
                emptySystemImage: "list.and.film",
                emptyMessage: L("No videos are available in this collection yet."),
                errorMessage: errorMessage,
                onRetry: retryCollection
            ) {
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var roadmapCollectionState: some View {
        switch collectionPhase {
        case .content:
            EmptyView()
        case .loading:
            EnglobedSkeletonView(style: .row)
        case .empty:
            YouTubeEmptyState(
                systemImage: "list.and.film",
                title: L("No videos are available in this collection yet."),
                presentation: .roadmap
            )
        case .error:
            YouTubeInlineErrorView(
                message: errorMessage ?? L("Something went wrong."),
                onRetry: retryCollection,
                presentation: .roadmap
            )
        case .offline:
            YouTubeInlineErrorView(
                message: L("You're offline. Check the network and try again."),
                onRetry: retryCollection,
                presentation: .roadmap
            )
        }
    }

    private var loadMoreButton: some View {
        Group {
            if presentation == .roadmap {
                YouTubeRoadmapActionPill(
                    title: L("Load more"),
                    id: "load-more-\(item.id)",
                    action: loadMoreFromButton
                )
            } else {
                Button(L("Load more"), action: loadMoreFromButton)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var loadingMoreView: some View {
        Group {
            if presentation == .roadmap {
                EnglobedSkeletonView(style: .row)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, EnglobedTheme.Design.space24)
            } else {
                MediaLoadingView(kind: .videoRow)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, EnglobedTheme.Design.space16)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: EnglobedTheme.Design.railSpacing) {
            if let url = displayThumbnail.flatMap(URL.init(string:)) {
                RemoteImage(url: url, targetSize: Self.thumbnailSize)
                    .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                    .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
            } else {
                Image(systemName: "list.and.film")
                    .font(EnglobedTheme.Design.icon(48))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                    .background(EnglobedTheme.Design.opaqueSurface)
                    .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(kindLabel)
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                Text(displayTitle)
                    .font(EnglobedTheme.Design.font(.title2, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(3)
                if let subtitle = displaySubtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(3)
                }
            }
            .frame(maxWidth: 960, alignment: .leading)
        }
    }

    @ViewBuilder
    private func actions(for page: YouTubeCollectionPage) -> some View {
        if !page.videos.isEmpty {
            Button(action: playAll) {
                Label(L("Play all"), systemImage: "play.fill")
            }
            .buttonStyle(MediaButtonStyle(kind: .primary))
            .prefersDefaultFocus(!page.videos.isEmpty, in: collectionScope)
            .focusSection()
        }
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
