import SwiftUI
import YouTubeKit

struct YouTubeRelatedHistorySectionView: View {
    let store: YouTubeRelatedHistoryStore
    let historyIDs: [YouTubeVideoID]
    let onOpen: (Item) -> Void
    let focusScopeID: String

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        store: YouTubeRelatedHistoryStore,
        historyIDs: [YouTubeVideoID],
        onOpen: @escaping (Item) -> Void,
        focusScopeID: String = "related-history"
    ) {
        self.store = store
        self.historyIDs = historyIDs
        self.onOpen = onOpen
        self.focusScopeID = focusScopeID
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    @ViewBuilder
    var body: some View {
        if showsSection {
            if !store.videos.isEmpty {
                Shelf(
                    title: L("Related to your history"),
                    isEmpty: false,
                    emptyMessage: L("No YouTube recommendations yet.")
                ) {
                    ForEach(store.videos, id: \.videoID) { video in
                        let item = YouTubeDiscoveryItem.video(video)
                        YouTubeCard(
                            item: item,
                            focus: YouTubeCardFocus(id: item.id, binding: $focusedItemID),
                            presentation: .roadmap,
                            onOpen: { open(video) }
                        )
                    }
                }
                .defaultFocus(
                    $focusedItemID,
                    restoredItemID ?? store.videos.first.map { "video:\($0.videoID.rawValue)" }
                )
                .onChange(of: focusedItemID) { _, newValue in
                    YouTubeFocusCache.remember(newValue, for: focusScopeID)
                }
                .onChange(of: store.videos.map { "video:\($0.videoID.rawValue)" }) { _, ids in
                    reconcile(ids)
                }
                .focusSection()
            } else if isLoading {
                SkeletonRow(title: L("Related to your history"), wide: true)
                    .accessibilityLabel(Text(L("Loading new videos…")))
            } else {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    sectionTitle
                    if case .failed(let message) = store.phase {
                        YouTubeInlineErrorView(
                            message: message,
                            onRetry: retry,
                            presentation: .roadmap
                        )
                    }
                }
                .focusSection()
            }
        }
    }

    private var sectionTitle: some View {
        Text(L("Related to your history"))
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
    }

    private var showsSection: Bool {
        guard !historyIDs.isEmpty else { return false }
        if !store.videos.isEmpty || isLoading { return true }
        if case .failed = store.phase { return true }
        return false
    }

    private var isLoading: Bool {
        if case .idle = store.phase { return true }
        if case .loading = store.phase { return true }
        return false
    }

    private func reconcile(_ ids: [String]) {
        let next = YouTubeFocusCache.reconciled(
            focusedID: focusedItemID,
            restoredID: restoredItemID,
            visibleIDs: ids
        )
        if next.focused != focusedItemID { focusedItemID = next.focused }
        if next.restored != restoredItemID { restoredItemID = next.restored }
        YouTubeFocusCache.remember(next.restored, for: focusScopeID)
    }

    private func retry() {
        Task { await store.load(for: historyIDs, force: true) }
    }

    private func open(_ video: YouTubeUpNextItem) {
        onOpen(YouTubeItemBridge.item(for: video))
    }
}
