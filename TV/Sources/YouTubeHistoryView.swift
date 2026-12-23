import SwiftUI
import YouTubeMusicKit

struct YouTubeHistoryView: View {
    let entries: [YouTubeLocalHistoryEntry]

    @Environment(\.dismiss) private var dismiss
    @State private var detailItem: Item?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(16)) {
                Button(L("Back")) { dismiss() }
                    .buttonStyle(SoftPillStyle())
                PageTitle(text: L("History"))
                if entries.isEmpty {
                    Text(L("No YouTube or YouTube Music history yet."))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                } else {
                    ForEach(entries) { entry in
                        YouTubeLocalVideoRowView(entry: entry) {
                            detailItem = YouTubeLocalItemBridge.item(for: entry.metadata)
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
    }
}
