import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeWatchLaterSectionView: View {
    let entries: [YouTubeLocalWatchLaterEntry]
    let onOpen: (Item) -> Void
    let onRemove: (YouTubeVideoID) -> Void

    @State private var pendingRemoval: YouTubeVideoID?
    @State private var showRemoveConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("Watch later"))
                .font(Theme.font(Theme.xl, .semibold))
            if entries.isEmpty {
                Text(L("No videos saved for later."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(entries) { entry in
                            YouTubeLocalVideoCardView(
                                metadata: entry.metadata,
                                progress: nil,
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) },
                                onRemove: { requestRemoval(entry.videoID) }
                            )
                        }
                    }
                    .padding(.vertical, Theme.px(8))
                }
                .scrollIndicators(.hidden)
            }
        }
        .focusSection()
        .alert(L("Remove from Watch later?"), isPresented: $showRemoveConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private func requestRemoval(_ videoID: YouTubeVideoID) {
        pendingRemoval = videoID
        showRemoveConfirmation = true
    }

    private func confirmRemoval() {
        guard let pendingRemoval else { return }
        onRemove(pendingRemoval)
        self.pendingRemoval = nil
    }
}
