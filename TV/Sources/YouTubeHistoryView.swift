import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeHistoryView: View {
    let entries: [YouTubeLocalHistoryEntry]

    @Environment(\.dismiss) private var dismiss
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(16)) {
                Button(L("Back")) { dismiss() }
                    .buttonStyle(SoftPillStyle())
                PageTitle(text: L("History"))
                if entries.isEmpty {
                    YouTubeEmptyState(
                        systemImage: "clock",
                        title: L("No history yet"),
                        message: L("Videos you watch on YouTube and YouTube Music will appear here.")
                    )
                } else {
                    ForEach(entries) { entry in
                        YouTubeRow(entry: entry) {
                            play(YouTubeLocalItemBridge.item(for: entry.metadata), startMs: nil)
                        }
                    }
                }
            }
            .pagePadding()
            .padding(.top, Theme.px(40))
            .padding(.bottom, Theme.px(64))
        }
        .edgeToEdge()
        .onExitCommand { dismiss() }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $collectionItem) { item in
            YouTubeCollectionView(item: item)
        }
        .youTubeItemMenu(play: play, openChannel: openCollection, showInfo: openInfo)
        .playFlow($choice)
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
}
