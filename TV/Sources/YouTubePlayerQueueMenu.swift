import SwiftUI

private enum YouTubePlayerQueueMenuAction {
    case playNext(Item)
    case append(Item)
}

struct YouTubePlayerQueueMenuView: View {
    let item: Item
    let playNext: () -> Void
    let addToQueue: () -> Void
    let cancel: () -> Void

    @Namespace private var menuScope

    var body: some View {
        ZStack {
            EnglobedTheme.Design.background
                .ignoresSafeArea()
            OptionsPanel(title: item.displayTitle, onDismiss: cancel) {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    ListRow(
                        title: L("Play next"),
                        systemImage: "play.fill",
                        action: playNext
                    )
                    .prefersDefaultFocus(true, in: menuScope)
                    ListRow(
                        title: L("Add to queue"),
                        systemImage: "list.bullets",
                        action: addToQueue
                    )
                    ListRow(
                        title: L("Cancel"),
                        systemImage: "xmark",
                        action: cancel
                    )
                }
            }
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .focusScope(menuScope)
    }
}

struct YouTubePlayerQueueMenuModifier: ViewModifier {
    @FocusedValue(\.youTubeItem) private var focusedItem
    @State private var menuItem: Item?
    @State private var pendingAction: YouTubePlayerQueueMenuAction?

    let playNext: (Item) -> Void
    let addToQueue: (Item) -> Void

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
                named: Text(L("Queue actions for %@", focusedItem?.displayTitle ?? ""))
            ) {
                guard menuItem == nil, pendingAction == nil, let focusedItem else { return }
                menuItem = focusedItem
            }
            .fullScreenCover(item: $menuItem, onDismiss: performPendingAction) { item in
                YouTubePlayerQueueMenuView(
                    item: item,
                    playNext: {
                        pendingAction = .playNext(item)
                        menuItem = nil
                    },
                    addToQueue: {
                        pendingAction = .append(item)
                        menuItem = nil
                    },
                    cancel: { menuItem = nil }
                )
            }
    }

    private func performPendingAction() {
        guard let pendingAction else { return }
        self.pendingAction = nil
        switch pendingAction {
        case .playNext(let item):
            playNext(item)
        case .append(let item):
            addToQueue(item)
        }
    }
}

extension View {
    func youTubePlayerQueueMenu(
        playNext: @escaping (Item) -> Void,
        addToQueue: @escaping (Item) -> Void
    ) -> some View {
        modifier(YouTubePlayerQueueMenuModifier(
            playNext: playNext,
            addToQueue: addToQueue
        ))
    }
}
