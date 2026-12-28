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
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        Shelf(
            title: L("Resume"),
            isEmpty: entries.isEmpty,
            emptyMessage: L("Nothing to resume") + "\n" + L("Start watching a video and it will appear here for quick resume."),
            accessory: hasHistory ? AnyView(historyPill) : nil
        ) {
            ForEach(entries) { entry in
                card(for: entry)
            }
        }
        .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
        .onChange(of: focusedItemID) { _, newValue in
            YouTubeFocusCache.remember(newValue, for: focusScopeID)
        }
        .onChange(of: entries.map(\.id)) { _, ids in reconcile(ids) }
        .focusSection()
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            HStack(alignment: .center) {
                Text(L("Resume"))
                    .font(EnglobedTheme.Design.font(.headline, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                Spacer(minLength: EnglobedTheme.Design.space16)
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
                            card(for: entry)
                        }
                    }
                    .padding(.vertical, MediaTheme.focusReserve)
                    .defaultFocus($focusedItemID, restoredItemID ?? entries.first?.id)
                    .onChange(of: focusedItemID) { _, newValue in
                        YouTubeFocusCache.remember(newValue, for: focusScopeID)
                    }
                    .onChange(of: entries.map(\.id)) { _, ids in reconcile(ids) }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
        .focusSection()
    }

    private func card(for entry: YouTubeLocalHistoryEntry) -> some View {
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

    private var historyPill: some View {
        SectionPills(
            items: [SectionPills.Item(id: "history", title: L("View history"))],
            selectedID: nil,
            onSelect: { _ in onShowHistory() }
        )
    }

    private func reconcile(_ ids: [String]) {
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
