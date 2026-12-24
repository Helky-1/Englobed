import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeWatchLaterSectionView: View {
    let entries: [YouTubeLocalWatchLaterEntry]
    let onOpen: (Item) -> Void
    let onRemove: (YouTubeVideoID) -> Void
    let focusScopeID: String

    @State private var pendingRemoval: YouTubeVideoID?
    @State private var showRemoveConfirmation = false
    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        entries: [YouTubeLocalWatchLaterEntry],
        onOpen: @escaping (Item) -> Void,
        onRemove: @escaping (YouTubeVideoID) -> Void,
        focusScopeID: String = "watch-later"
    ) {
        self.entries = entries
        self.onOpen = onOpen
        self.onRemove = onRemove
        self.focusScopeID = focusScopeID
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("Watch later"))
                .font(Theme.font(Theme.xl, .semibold))
            if entries.isEmpty {
                YouTubeEmptyState(
                    systemImage: "clock",
                    title: L("Watch later is empty"),
                    message: L("Save videos to watch them later from any video page.")
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: YouTubeLayout.cardSpacing) {
                        ForEach(entries) { entry in
                            YouTubeCard(
                                metadata: entry.metadata,
                                progress: nil,
                                focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID),
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) },
                                onRemove: { requestRemoval(entry.videoID) }
                            )
                        }
                    }
                    .padding(.vertical, Theme.px(8))
                    .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
                    .onChange(of: focusedItemID) { _, newValue in
                        YouTubeFocusCache.remember(newValue, for: focusScopeID)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .focusSection()
        .alert(L("Remove from Watch later?"), isPresented: $showRemoveConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private func requestRemoval(_ videoID: YouTubeVideoID) {
        pendingRemoval = videoID
        showRemoveConfirmation = true
    }

    private func confirmRemoval() {
        guard let pendingRemoval else { return }
        onRemove(pendingRemoval)
        self.pendingRemoval = nil
    }
}
