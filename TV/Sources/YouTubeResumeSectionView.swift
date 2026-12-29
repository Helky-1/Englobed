import SwiftUI
import YouTubeMusicKit

struct YouTubeResumeSectionView: View {
    let entries: [YouTubeLocalHistoryEntry]
    let hasHistory: Bool
    let onOpen: (Item) -> Void
    let onShowHistory: () -> Void
    let focusScopeID: String
    let focusNamespace: Namespace.ID?

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        entries: [YouTubeLocalHistoryEntry],
        hasHistory: Bool,
        onOpen: @escaping (Item) -> Void,
        onShowHistory: @escaping () -> Void,
        focusScopeID: String = "resume",
        focusNamespace: Namespace.ID? = nil
    ) {
        self.entries = entries
        self.hasHistory = hasHistory
        self.onOpen = onOpen
        self.onShowHistory = onShowHistory
        self.focusScopeID = focusScopeID
        self.focusNamespace = focusNamespace
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    var body: some View {
        Shelf(
            title: L("Resume"),
            isEmpty: entries.isEmpty,
            emptyMessage: L("Nothing to resume") + "\n" + L("Start watching a video and it will appear here for quick resume."),
            accessory: hasHistory ? AnyView(historyPill) : nil
        ) {
            ForEach(entries) { entry in
                card(for: entry)
            }
        }
        .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
        .onChange(of: focusedItemID) { _, newValue in
            YouTubeFocusCache.remember(newValue, for: focusScopeID)
        }
        .onChange(of: entries.map(\.id)) { _, ids in reconcile(ids) }
        .focusSection()
    }

    private func card(for entry: YouTubeLocalHistoryEntry) -> some View {
        YouTubeCard(
            metadata: entry.metadata,
            progress: entry.progress,
            focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID),
            onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) }
        )
        .youTubeDefaultFocus(
            entry.id == (restoredItemID ?? entries.first?.id),
            namespace: focusNamespace
        )
    }

    private var historyPill: some View {
        SectionPills(
            items: [SectionPills.Item(id: "history", title: L("View history"))],
            selectedID: nil,
            onSelect: { _ in onShowHistory() }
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
        YouTubeFocusCache.remember(next.restored, for: focusScopeID)
    }
}
