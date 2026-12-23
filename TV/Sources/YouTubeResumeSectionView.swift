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
                Text(L("No video to resume yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(entries) { entry in
                            YouTubeLocalVideoCardView(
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
