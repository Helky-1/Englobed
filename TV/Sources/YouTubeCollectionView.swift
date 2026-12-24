import EnglobeDCore
import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeCollectionView: View {
    let item: YouTubeDiscoveryItem

    @Environment(\.dismiss) private var dismiss
    @State private var page: YouTubeCollectionPage?
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var detailItem: Item?
    @State private var selectedCollection: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @Bindable private var reachability = NetworkReachability.shared
    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(item: YouTubeDiscoveryItem) {
        self.item = item
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: "collection-\(item.id)"))
    }

    private static let client = YouTubeDiscoveryClient(
        localeProvider: appYouTubeInnerTubeLocaleProvider,
        popularTitle: L("Popular")
    )
    private static let thumbnailSize = CGSize(width: Theme.px(240), height: Theme.px(135))

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: YouTubeLayout.sectionSpacing) {
                Button {
                    dismiss()
                } label: {
                    Label(L("Back"), systemImage: "arrow.left")
                }
                .buttonStyle(SoftPillStyle())

                header
                if let channelID {
                    YouTubeFollowButtonView(
                        channelID: channelID,
                        title: displayTitle,
                        thumbnailURL: displayThumbnail
                    )
                }

                if page == nil {
                    ContentStateView(
                        phase: collectionPhase,
                        errorMessage: errorMessage,
                        emptyMessage: L("No videos are available in this collection yet."),
                        onRetry: retryCollection,
                        skeletonStyle: .wide
                    ) {
                        EmptyView()
                    }
                } else if let page {
                    actions(for: page)
                    if page.items.isEmpty, !isLoading {
                        ContentStateView(
                            phase: collectionPhase,
                            errorMessage: errorMessage,
                            emptyMessage: L("No videos are available in this collection yet."),
                            onRetry: retryCollection,
                            skeletonStyle: .wide
                        ) {
                            EmptyView()
                        }
                    }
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
                    if page.nextContinuation != nil, !isLoadingMore {
                        Button(L("Load more"), action: loadMoreFromButton)
                        .buttonStyle(SoftPillStyle())
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if isLoadingMore {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Theme.px(8))
                    }
                }
            }
            .youTubePagePadding()
            .defaultFocus($focusedItemID, restoredItemID ?? page?.items.first?.id)
            .onChange(of: focusedItemID) { _, newValue in
                YouTubeFocusCache.remember(newValue, for: "collection-\(item.id)")
            }
        }
        .mediaEdgeToEdge()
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
        .youTubeItemMenu(play: play, openChannel: openCollection, showInfo: openInfo)
        .playFlow($choice)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: Theme.px(24)) {
            if let url = displayThumbnail.flatMap(URL.init(string:)) {
                RemoteImage(url: url, targetSize: Self.thumbnailSize)
                    .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                    .clipShape(.rect(cornerRadius: Theme.px(12)))
            } else {
                Image(systemName: "list.and.film")
                    .font(Theme.symbol(44))
                    .foregroundStyle(Theme.gray400)
                    .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                    .background(Theme.gray800)
                    .clipShape(.rect(cornerRadius: Theme.px(12)))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                Text(kindLabel)
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(Theme.gray400)
                Text(displayTitle)
                    .font(Theme.font(Theme.xl3, .bold))
                    .lineLimit(3)
                if let subtitle = displaySubtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(3)
                }
            }
            .frame(maxWidth: Theme.px(720), alignment: .leading)
        }
    }

    @ViewBuilder
    private func actions(for page: YouTubeCollectionPage) -> some View {
        if !page.videos.isEmpty {
            Button(action: playAll) {
                Label(L("Play all"), systemImage: "play.fill")
            }
            .buttonStyle(PrimaryPillStyle())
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
        page = nil
        do {
            let loaded = try await Self.client.collection(
                browseID: collection.browseID,
                title: collection.title,
                subtitle: collection.subtitle,
                thumbnailURL: collection.thumbnailURL
            )
            guard !Task.isCancelled else { return }
            page = loaded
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
        guard let page,
              let collection = item.collection,
              let continuation = page.nextContinuation,
              !isLoadingMore else {
            return
        }
        isLoadingMore = true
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
            self.page = page.appending(loaded)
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
