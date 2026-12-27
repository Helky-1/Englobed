import SwiftUI
import YouTubeMusicKit

struct MusicSavedCollectionsSectionView: View {
    let title: String
    let collections: [YouTubeMusicSavedCollection]
    let onOpen: (YouTubeMusicSavedCollection) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(title)
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .pagePadding()

            if collections.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("Nothing to show yet.")
                )
                .pagePadding()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: MediaTheme.cardSpacing) {
                        ForEach(collections, id: \.browseID) { entry in
                            MusicCollectionCard(collection: entry.collection) {
                                onOpen(entry)
                            }
                        }
                    }
                    .padding(.horizontal, pageMargin)
                    .padding(.vertical, MediaTheme.focusReserve)
                }
                .scrollClipDisabled()
                .focusSection()
            }
        }
    }
}
