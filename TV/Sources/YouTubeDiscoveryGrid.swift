import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryGrid: View {
    let items: [YouTubeDiscoveryItem]
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil
    let focusScopeID: String

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    private let columns = [GridItem(.adaptive(minimum: YouTubeCard.size.width), spacing: YouTubeLayout.cardSpacing)]

    init(
        items: [YouTubeDiscoveryItem],
        onOpen: @escaping (YouTubeDiscoveryItem) -> Void,
        onLoadMore: (() -> Void)? = nil,
        focusScopeID: String = "grid"
    ) {
        self.items = items
        self.onOpen = onOpen
        self.onLoadMore = onLoadMore
        self.focusScopeID = focusScopeID
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: YouTubeLayout.gridSpacing) {
            ForEach(items) { item in
                YouTubeCard(
                    item: item,
                    focus: YouTubeCardFocus(id: item.id, binding: $focusedItemID)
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
        .padding(.horizontal, Theme.px(4))
        .frame(maxWidth: .infinity, alignment: .leading)
        .defaultFocus($focusedItemID, restoredItemID ?? items.first?.id)
        .onChange(of: focusedItemID) { _, newValue in
            YouTubeFocusCache.remember(newValue, for: focusScopeID)
        }
        .focusSection()
    }
}
