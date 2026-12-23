import SwiftUI
import YouTubeMusicKit

struct YouTubeResumeSectionView: View {
    let entries: [YouTubeLocalHistoryEntry]
    let hasHistory: Bool
    let onOpen: (Item) -> Void
    let onShowHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(L("Resume"))
                    .font(Theme.font(Theme.xl, .semibold))
                Spacer(minLength: Theme.px(12))
                if hasHistory {
                    Button(L("View history"), action: onShowHistory)
                        .buttonStyle(SoftPillStyle())
                }
            }
            if entries.isEmpty {
                YouTubeEmptyState(
                    systemImage: "play.circle",
                    title: L("Nothing to resume"),
                    message: L("Start watching a video and it will appear here for quick resume.")
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(entries) { entry in
                            YouTubeCard(
                                metadata: entry.metadata,
                                progress: entry.progress,
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) }
                            )
                        }
                    }
                    .padding(.vertical, Theme.px(8))
                }
                .scrollIndicators(.hidden)
            }
        }
        .focusSection()
    }
}
