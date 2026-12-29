import SwiftUI
import YouTubeKit

extension FocusedValues {
    @Entry var youTubeItem: Item?
}

extension EnvironmentValues {
    @Entry var youTubeItemMenuPresented = false
}

private enum YouTubeItemMenuAction {
    case play(Item, Double?)
    case channel(YouTubeDiscoveryItem)
    case info(Item)
}

struct YouTubeItemMenuModifier: ViewModifier {
    @FocusedValue(\.youTubeItem) private var focusedItem
    @State private var menuItem: Item?
    @State private var pendingAction: YouTubeItemMenuAction?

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

extension View {
    func youTubeItemMenu(
        play: @escaping (Item, Double?) -> Void,
        openChannel: @escaping (YouTubeDiscoveryItem) -> Void,
        showInfo: @escaping (Item) -> Void,
        removeWatchLater: @escaping (YouTubeVideoID) -> Void
    ) -> some View {
        modifier(YouTubeItemMenuModifier(
            play: play,
            openChannel: openChannel,
            showInfo: showInfo,
            removeWatchLater: removeWatchLater
        ))
    }
}
