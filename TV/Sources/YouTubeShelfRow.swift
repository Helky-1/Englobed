import SwiftUI
import YouTubeKit

struct YouTubeShelfRow: View {
    let shelf: YouTubeDiscoveryShelf
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil
    let focusScopeID: String
    let presentation: YouTubePresentationMode

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        shelf: YouTubeDiscoveryShelf,
        onOpen: @escaping (YouTubeDiscoveryItem) -> Void,
        onLoadMore: (() -> Void)? = nil,
        focusScopeID: String? = nil,
        presentation: YouTubePresentationMode = .legacy
    ) {
        self.shelf = shelf
        self.onOpen = onOpen
        self.onLoadMore = onLoadMore
        let scope = focusScopeID ?? shelf.id
        self.focusScopeID = scope
        self.presentation = presentation
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: scope))
    }

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        Shelf(
            title: shelf.title ?? L("Recommended"),
            isEmpty: shelf.items.isEmpty,
            emptyMessage: L("No YouTube recommendations yet.")
        ) {
            cards
        }
        .defaultFocus($focusedItemID, restoredItemID ?? shelf.items.first?.id)
        .onChange(of: focusedItemID) { _, newValue in
            YouTubeFocusCache.remember(newValue, for: focusScopeID)
        }
        .onChange(of: shelf.items.map(\.id)) { _, ids in reconcile(ids) }
        .focusSection()
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(shelf.title ?? L("Recommended"))
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: YouTubeLayout.cardSpacing) {
                    cards
                }
                .padding(.vertical, MediaTheme.focusReserve)
                .defaultFocus($focusedItemID, restoredItemID ?? shelf.items.first?.id)
                .onChange(of: focusedItemID) { _, newValue in
                    YouTubeFocusCache.remember(newValue, for: focusScopeID)
                }
                .onChange(of: shelf.items.map(\.id)) { _, ids in reconcile(ids) }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .focusSection()
    }

    @ViewBuilder
    private var cards: some View {
        ForEach(shelf.items) { item in
            YouTubeCard(
                item: item,
                focus: YouTubeCardFocus(id: item.id, binding: $focusedItemID),
                presentation: presentation
            ) {
                onOpen(item)
            }
            .onAppear {
                if item.id == shelf.items.last?.id {
                    onLoadMore?()
                }
            }
        }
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
