import SwiftUI
import YouTubeKit

private enum YouTubeRoadmapItemMenuAction {
    case play(Item, Double?)
    case channel(YouTubeDiscoveryItem)
    case info(Item)
}

struct YouTubeRoadmapItemMenuModifier: ViewModifier {
    @FocusedValue(\.youTubeItem) private var focusedItem
    @State private var menuItem: Item?
    @State private var pendingAction: YouTubeRoadmapItemMenuAction?

    let play: (Item, Double?) -> Void
    let openChannel: (YouTubeDiscoveryItem) -> Void
    let showInfo: (Item) -> Void
    let removeWatchLater: (YouTubeVideoID) -> Void

    func body(content: Content) -> some View {
        content
            .environment(\.youTubeItemMenuPresented, menuItem != nil)
            .overlay {
                PressHold(
                    presses: [.select],
                    begin: { _ in
                        guard menuItem == nil, pendingAction == nil, let focusedItem else { return false }
                        menuItem = focusedItem
                        return true
                    },
                    end: {}
                )
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
            .accessibilityAction(
                named: Text(L("Actions for %@", focusedItem?.displayTitle ?? ""))
            ) {
                guard menuItem == nil, pendingAction == nil, let focusedItem else { return }
                menuItem = focusedItem
            }
            .fullScreenCover(item: $menuItem, onDismiss: performPendingAction) { item in
                YouTubeItemMenuView(
                    item: item,
                    play: { item, startMs in
                        pendingAction = .play(item, startMs)
                        menuItem = nil
                    },
                    openChannel: { collection in
                        pendingAction = .channel(collection)
                        menuItem = nil
                    },
                    showInfo: { item in
                        pendingAction = .info(item)
                        menuItem = nil
                    },
                    cancel: { menuItem = nil },
                    presentation: .roadmap,
                    removeWatchLater: { videoID in
                        menuItem = nil
                        self.removeWatchLater(videoID)
                    }
                )
            }
    }

    private func performPendingAction() {
        guard let pendingAction else { return }
        self.pendingAction = nil
        switch pendingAction {
        case .play(let item, let startMs): play(item, startMs)
        case .channel(let collection): openChannel(collection)
        case .info(let item): showInfo(item)
        }
    }
}

struct YouTubeAdaptiveItemMenuModifier: ViewModifier {
    @Environment(\.youTubePresentationMode) private var presentation

    let play: (Item, Double?) -> Void
    let openChannel: (YouTubeDiscoveryItem) -> Void
    let showInfo: (Item) -> Void
    let removeWatchLater: (YouTubeVideoID) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if presentation == .roadmap {
            content.modifier(YouTubeRoadmapItemMenuModifier(
                play: play,
                openChannel: openChannel,
                showInfo: showInfo,
                removeWatchLater: removeWatchLater
            ))
        } else {
            content.modifier(YouTubeItemMenuModifier(
                play: play,
                openChannel: openChannel,
                showInfo: showInfo
            ))
        }
    }
}

extension View {
    func youTubeRoadmapItemMenu(
        play: @escaping (Item, Double?) -> Void,
        openChannel: @escaping (YouTubeDiscoveryItem) -> Void,
        showInfo: @escaping (Item) -> Void,
        removeWatchLater: @escaping (YouTubeVideoID) -> Void
    ) -> some View {
        modifier(YouTubeRoadmapItemMenuModifier(
            play: play,
            openChannel: openChannel,
            showInfo: showInfo,
            removeWatchLater: removeWatchLater
        ))
    }

    func youTubeAdaptiveItemMenu(
        play: @escaping (Item, Double?) -> Void,
        openChannel: @escaping (YouTubeDiscoveryItem) -> Void,
        showInfo: @escaping (Item) -> Void,
        removeWatchLater: @escaping (YouTubeVideoID) -> Void
    ) -> some View {
        modifier(YouTubeAdaptiveItemMenuModifier(
            play: play,
            openChannel: openChannel,
            showInfo: showInfo,
            removeWatchLater: removeWatchLater
        ))
    }
}
