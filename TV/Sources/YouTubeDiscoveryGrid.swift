import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryGrid: View {
    let items: [YouTubeDiscoveryItem]
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil

    private let columns = [GridItem(.adaptive(minimum: YouTubeCard.size.width), spacing: Theme.px(16))]

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.px(20)) {
            ForEach(items) { item in
                YouTubeCard(item: item) {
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
        .focusSection()
    }
}
