import SwiftUI
import YouTubeMusicKit

struct YouTubeResumeSectionView: View {
    let entries: [YouTubeLocalHistoryEntry]
    let hasHistory: Bool
    let onOpen: (Item) -> Void
    let onShowHistory: () -> Void
    let focusScopeID: String

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        entries: [YouTubeLocalHistoryEntry],
        hasHistory: Bool,
        onOpen: @escaping (Item) -> Void,
        onShowHistory: @escaping () -> Void,
        focusScopeID: String = "resume"
    ) {
        self.entries = entries
        self.hasHistory = hasHistory
        self.onOpen = onOpen
        self.onShowHistory = onShowHistory
        self.focusScopeID = focusScopeID
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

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
                    LazyHStack(alignment: .top, spacing: YouTubeLayout.cardSpacing) {
                        ForEach(entries) { entry in
                            YouTubeCard(
                                metadata: entry.metadata,
                                progress: entry.progress,
                                focus: YouTubeCardFocus(id: entry.id, binding: $focusedItemID),
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) }
                            )
                        }
                    }
                    .padding(.vertical, Theme.px(8))
                    .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
                    .onChange(of: focusedItemID) { _, newValue in
                        YouTubeFocusCache.remember(newValue, for: focusScopeID)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .focusSection()
    }
}
