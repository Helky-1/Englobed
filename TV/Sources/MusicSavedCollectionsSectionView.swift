import SwiftUI
import YouTubeMusicKit

struct MusicSavedCollectionsSectionView: View {
    let title: String
    let collections: [YouTubeMusicSavedCollection]
    let onOpen: (YouTubeMusicSavedCollection) -> Void

    var body: some View {
        Shelf(
            title: title,
            isEmpty: collections.isEmpty,
            emptyMessage: L("Nothing to show yet.")
        ) {
            ForEach(collections, id: \.browseID) { entry in
                MusicCollectionCard(collection: entry.collection) {
                    onOpen(entry)
                }
            }
        }
        .pagePadding()
    }
}
