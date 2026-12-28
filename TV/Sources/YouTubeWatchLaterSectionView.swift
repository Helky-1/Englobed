import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeWatchLaterSectionView: View {
    static let roadmapFocusCacheKey = "roadmap-watch-later"
    static let roadmapDidRemove = Notification.Name("englobed.youtube.roadmap-watch-later.did-remove")

    let entries: [YouTubeLocalWatchLaterEntry]
    let onOpen: (Item) -> Void
    let onRemove: (YouTubeVideoID) -> Void
    var presentation: YouTubePresentationMode = .legacy

    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope
    @State private var pendingRemoval: YouTubeVideoID?
    @State private var showRemoveConfirmation = false
    @State private var restoredEntryID: YouTubeVideoID?
    @State private var focusRestorePending = false
    @FocusState private var focusedEntryID: String?

    var body: some View {
        Group {
            if presentation == .roadmap {
                roadmapContent
            } else {
                legacyContent
            }
        }
        .focusScope(scope)
        .focusSection()
        .onChange(of: entries.map(\.id)) { _, ids in
            if let currentFocusedID = focusedEntryID, !ids.contains(currentFocusedID) {
                focusedEntryID = ids.first
            }
            if let currentRestoredID = restoredEntryID,
               !entries.contains(where: { $0.videoID == currentRestoredID }) {
                restoredEntryID = entries.first?.videoID
            }
        }
        .onChange(of: isActive) { _, active in
            guard !active else { return }
            pendingRemoval = nil
            showRemoveConfirmation = false
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.roadmapDidRemove)) { _ in
            guard presentation == .roadmap, isActive else { return }
            resetFocus(in: scope)
        }
        .alert(L("Remove from Watch later?"), isPresented: $showRemoveConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private var roadmapContent: some View {
        Shelf(
            title: L("Watch later"),
            isEmpty: entries.isEmpty,
            emptyMessage: L("Watch later is empty") + "\n" + L("Save videos to watch them later from any video page.")
        ) {
            cards
        }
        .youTubeRoadmapRailFocus(
            true,
            binding: $focusedEntryID,
            currentID: focusedEntryID,
            restoredID: YouTubeFocusCache.id(for: Self.roadmapFocusCacheKey) ?? entries.first?.id,
            cacheKey: Self.roadmapFocusCacheKey
        )
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(L("Watch later"))
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            if entries.isEmpty {
                YouTubeEmptyState(
                    systemImage: "clock",
                    title: L("Watch later is empty"),
                    message: L("Save videos to watch them later from any video page.")
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.space24) {
                        cards
                    }
                    .padding(.vertical, MediaTheme.focusReserve)
                    .youTubeRoadmapRailFocus(
                        presentation == .roadmap,
                        binding: $focusedEntryID,
                        currentID: focusedEntryID,
                        restoredID: YouTubeFocusCache.id(for: Self.roadmapFocusCacheKey) ?? entries.first?.id,
                        cacheKey: Self.roadmapFocusCacheKey
                    )
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder
    private var cards: some View {
        ForEach(entries) { entry in
            YouTubeCard(
                metadata: entry.metadata,
                progress: nil,
                focus: presentation == .roadmap
                    ? YouTubeCardFocus(id: entry.id, binding: $focusedEntryID)
                    : nil,
                presentation: presentation,
                onOpen: { onOpen(YouTubeLocalItemBridge.item(for: entry.metadata)) },
                onRemove: { requestRemoval(entry.videoID) }
            )
            .prefersDefaultFocus(
                focusRestorePending && entry.videoID == restoredEntryID,
                in: scope
            )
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
