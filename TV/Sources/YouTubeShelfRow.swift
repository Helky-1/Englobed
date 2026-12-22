import SwiftUI
import YouTubeKit

struct YouTubeShelfRow: View {
    let shelf: YouTubeDiscoveryShelf
    let onOpen: (YouTubeDiscoveryItem) -> Void
    var onLoadMore: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(shelf.title ?? L("Recommended"))
                .font(Theme.font(Theme.xl, .semibold))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(shelf.items) { item in
                        YouTubeDiscoveryCard(item: item) {
                            onOpen(item)
                        }
                        .onAppear {
                            if item.id == shelf.items.last?.id {
                                onLoadMore?()
                            }
                        }
                    }
                }
                .padding(.vertical, Theme.px(8))
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .focusSection()
    }
}
