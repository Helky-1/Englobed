import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryGrid: View {
    let items: [YouTubeDiscoveryItem]
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil
    let focusScopeID: String
    let presentation: YouTubePresentationMode

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    private var columns: [GridItem] {
        let count = presentation == .roadmap
            ? 4
            : RefonteGridLayout.columnCount(width: YouTubeCard.size.width)
        return RefonteGridLayout.columns(
            count: count,
            spacing: YouTubeLayout.cardSpacing(for: presentation)
        )
    }

    init(
        items: [YouTubeDiscoveryItem],
        onOpen: @escaping (YouTubeDiscoveryItem) -> Void,
        onLoadMore: (() -> Void)? = nil,
        focusScopeID: String = "grid",
        presentation: YouTubePresentationMode = .legacy
    ) {
        self.items = items
        self.onOpen = onOpen
        self.onLoadMore = onLoadMore
        self.focusScopeID = focusScopeID
        self.presentation = presentation
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: YouTubeLayout.gridSpacing(for: presentation)) {
            ForEach(items) { item in
                YouTubeCard(
                    item: item,
                    focus: YouTubeCardFocus(id: item.id, binding: $focusedItemID),
                    presentation: presentation
                ) {
                    onOpen(item)
                }
                .onAppear {
                    if item.id == items.last?.id {
                        onLoadMore?()
                    }
                }
            }
        }
        .padding(
            presentation == .roadmap
                ? Edge.Set.vertical
                : Edge.Set.all,
            presentation == .roadmap ? EnglobedTheme.Design.space24 : MediaTheme.focusReserve
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .defaultFocus($focusedItemID, restoredItemID ?? items.first?.id)
        .onChange(of: focusedItemID) { _, newValue in
            YouTubeFocusCache.remember(newValue, for: focusScopeID)
        }
        .onChange(of: items.map(\.id)) { _, ids in
            let next = YouTubeFocusCache.reconciled(
                focusedID: focusedItemID,
                restoredID: restoredItemID,
                visibleIDs: ids
            )
            if next.focused != focusedItemID { focusedItemID = next.focused }
            if next.restored != restoredItemID { restoredItemID = next.restored }
            YouTubeFocusCache.remember(next.restored, for: focusScopeID)
        }
        .focusSection()
    }
}
