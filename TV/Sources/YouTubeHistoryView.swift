import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeHistoryView: View {
    let entries: [YouTubeLocalHistoryEntry]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.youTubePresentationMode) private var presentation
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(entries: [YouTubeLocalHistoryEntry]) {
        self.entries = entries
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: "history"))
    }

    var body: some View {
        Group {
            if presentation == .roadmap {
                roadmapContent
            } else {
                legacyContent
            }
        }
        .onExitCommand { dismiss() }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $collectionItem) { item in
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

    private var roadmapContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                Text(L("History"))
                    .font(EnglobedTheme.Design.font(.title2, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                if entries.isEmpty {
                    YouTubeEmptyState(
                        systemImage: "clock",
                        title: L("No history yet"),
                        message: L("Videos you watch on YouTube and YouTube Music will appear here."),
                        presentation: .roadmap
                    )
                } else {
                    ForEach(entries) { entry in
                        YouTubeRow(
                            entry: entry,
                            focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID)
                        ) {
                            play(YouTubeLocalItemBridge.item(for: entry.metadata), startMs: nil)
                        }
                    }
                }
            }
            .youTubePagePadding(for: .roadmap)
            .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
            .onChange(of: focusedItemID) { _, newValue in
                YouTubeFocusCache.remember(newValue, for: "history")
            }
            .onChange(of: entries.map(\.id)) { _, ids in reconcile(ids) }
        }
        .background(EnglobedTheme.Design.background)
        .focusSection()
    }

    private var legacyContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                Button(L("Back")) { dismiss() }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                Text(L("History"))
                    .font(EnglobedTheme.Design.font(.title2, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                if entries.isEmpty {
                    YouTubeEmptyState(
                        systemImage: "clock",
                        title: L("No history yet"),
                        message: L("Videos you watch on YouTube and YouTube Music will appear here.")
                    )
                } else {
                    ForEach(entries) { entry in
                        YouTubeRow(
                            entry: entry,
                            focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID)
                        ) {
                            play(YouTubeLocalItemBridge.item(for: entry.metadata), startMs: nil)
                        }
                    }
                }
            }
            .youTubePagePadding()
            .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
            .onChange(of: focusedItemID) { _, newValue in
                YouTubeFocusCache.remember(newValue, for: "history")
            }
            .onChange(of: entries.map(\.id)) { _, ids in reconcile(ids) }
        }
        .mediaEdgeToEdge()
    }

    private func reconcile(_ ids: [String]) {
        let next = YouTubeFocusCache.reconciled(
            focusedID: focusedItemID,
            restoredID: restoredItemID,
            visibleIDs: ids
        )
        if next.focused != focusedItemID { focusedItemID = next.focused }
        if next.restored != restoredItemID { restoredItemID = next.restored }
        YouTubeFocusCache.remember(next.restored, for: "history")
    }

    private func play(_ item: Item, startMs: Double?) {
        choice = YouTubePlayChoice.make(for: item, startMs: startMs)
    }

    private func openCollection(_ item: YouTubeDiscoveryItem) {
        collectionItem = item
    }

    private func openInfo(_ item: Item) {
        detailItem = item
    }

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        _ = localData.removeWatchLater(videoID)
    }
}
