import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryGrid: View {
    let items: [YouTubeDiscoveryItem]
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil

    private let columnCount = 4

    var body: some View {
        LazyVStack(alignment: .leading, spacing: Theme.px(20)) {
            ForEach(Array(stride(from: 0, to: items.count, by: columnCount)), id: \.self) { start in
                let rowItems = Array(items[start..<min(start + columnCount, items.count)])
                HStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(rowItems) { item in
                        YouTubeDiscoveryCard(item: item) {
                            onOpen(item)
                        }
                        .onAppear {
                            if item.id == items.last?.id {
                                onLoadMore?()
                            }
                        }
                    }
                    if rowItems.count < columnCount {
                        ForEach(0..<(columnCount - rowItems.count), id: \.self) { _ in
                            Color.clear.frame(width: YouTubeDiscoveryCard.size.width)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
}
