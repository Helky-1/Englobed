import SwiftUI
import YouTubeMusicKit

struct YouTubeResumeSectionView: View {
    let entries: [YouTubeLocalHistoryEntry]
    let hasHistory: Bool
    let onOpen: (Item) -> Void
    let onShowHistory: () -> Void
    let focusScopeID: String
    let presentation: YouTubePresentationMode
    let focusNamespace: Namespace.ID?

    @FocusState private var focusedItemID: String?
    @State private var restoredItemID: String?

    init(
        entries: [YouTubeLocalHistoryEntry],
        hasHistory: Bool,
        onOpen: @escaping (Item) -> Void,
        onShowHistory: @escaping () -> Void,
        focusScopeID: String = "resume",
        presentation: YouTubePresentationMode = .legacy,
        focusNamespace: Namespace.ID? = nil
    ) {
        self.entries = entries
        self.hasHistory = hasHistory
        self.onOpen = onOpen
        self.onShowHistory = onShowHistory
        self.focusScopeID = focusScopeID
        self.presentation = presentation
        self.focusNamespace = focusNamespace
        _restoredItemID = State(initialValue: YouTubeFocusCache.id(for: focusScopeID))
    }

    var body: some View {
        content
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            HStack(alignment: .center) {
                Text(L("Resume"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                Spacer(minLength: MediaTheme.contentSpacing)
                if hasHistory {
                    Button(L("View history"), action: onShowHistory)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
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
                                presentation: presentation,
                                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) }
                            )
                            .youTubeDefaultFocus(
                                presentation == .roadmap && entry.id == (restoredItemID ?? entries.first?.id),
                                namespace: focusNamespace
                            )
                        }
                    }
                    .padding(.vertical, MediaTheme.focusReserve)
                    .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
                    .onChange(of: focusedItemID) { _, newValue in
                        YouTubeFocusCache.remember(newValue, for: focusScopeID)
                    }
                    .onChange(of: entries.map(\.id)) { _, ids in
                        let next = YouTubeFocusCache.reconciled(
                            focusedID: focusedItemID,
                            restoredID: restoredItemID,
                            visibleIDs: ids
                        )
                        if next.focused != focusedItemID { focusedItemID = next.focused }
                        if next.restored != restoredItemID { restoredItemID = next.restored }
                        YouTubeFocusCache.remember(next.restored, for: focusScopeID)
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
        .focusSection()
    }
}
