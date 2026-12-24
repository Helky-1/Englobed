import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeWatchLaterSectionView: View {
    let entries: [YouTubeLocalWatchLaterEntry]
    let onOpen: (Item) -> Void
    let onRemove: (YouTubeVideoID) -> Void

    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope
    @State private var pendingRemoval: YouTubeVideoID?
    @State private var showRemoveConfirmation = false
    @State private var restoredEntryID: YouTubeVideoID?
    @State private var focusRestorePending = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("Watch later"))
                .font(Theme.font(Theme.xl, .semibold))
            if entries.isEmpty {
                YouTubeEmptyState(
                    systemImage: "clock",
                    title: L("Watch later is empty"),
                    message: L("Save videos to watch them later from any video page.")
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(entries) { entry in
                            YouTubeCard(
                                metadata: entry.metadata,
                                progress: nil,
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) },
                                onRemove: { requestRemoval(entry.videoID) }
                            )
                            .prefersDefaultFocus(
                                focusRestorePending && entry.videoID == restoredEntryID,
                                in: scope
                            )
                        }
                    }
                    .padding(.vertical, Theme.px(8))
                }
                .scrollIndicators(.hidden)
            }
        }
        .focusScope(scope)
        .focusSection()
        .onChange(of: isActive) { _, active in
            guard !active else { return }
            pendingRemoval = nil
            showRemoveConfirmation = false
        }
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
        restoredEntryID = YouTubeLocalWatchLaterPolicy.focusID(
            afterRemoving: pendingRemoval,
            from: entries
        )
        focusRestorePending = true
        onRemove(pendingRemoval)
        self.pendingRemoval = nil
        if isActive { resetFocus(in: scope) }
    }
}
