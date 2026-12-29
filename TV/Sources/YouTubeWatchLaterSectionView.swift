import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeWatchLaterSectionView: View {
    static let roadmapFocusCacheKey = "roadmap-watch-later"
    static let roadmapDidRemove = Notification.Name("englobed.youtube.roadmap-watch-later.did-remove")

    let entries: [YouTubeLocalWatchLaterEntry]
    let onOpen: (Item) -> Void

    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope
    @FocusState private var focusedEntryID: String?

    var body: some View {
        Shelf(
            title: L("Watch later"),
            isEmpty: entries.isEmpty,
            emptyMessage: L("Watch later is empty") + "\n" + L("Save videos to watch them later from any video page.")
        ) {
            cards
        }
        .youTubeRailFocus(
            binding: $focusedEntryID,
            currentID: focusedEntryID,
            restoredID: YouTubeFocusCache.id(for: Self.roadmapFocusCacheKey) ?? entries.first?.id,
            cacheKey: Self.roadmapFocusCacheKey
        )
        .focusScope(scope)
        .focusSection()
        .onChange(of: entries.map(\.id)) { _, ids in
            if let currentFocusedID = focusedEntryID, !ids.contains(currentFocusedID) {
                focusedEntryID = ids.first
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.roadmapDidRemove)) { _ in
            guard isActive else { return }
            resetFocus(in: scope)
        }
    }

    @ViewBuilder
    private var cards: some View {
        ForEach(entries) { entry in
            YouTubeCard(
                metadata: entry.metadata,
                progress: nil,
                focus: YouTubeCardFocus(id: entry.id, binding: $focusedEntryID),
                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) }
            )
        }
    }
}
