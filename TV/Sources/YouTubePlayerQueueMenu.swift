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
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(item.displayTitle)
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .lineLimit(3)
                .padding(.bottom, MediaTheme.compactSpacing)
            Button(L("Play next"), action: playNext)
                .buttonStyle(MediaMenuRowStyle())
                .prefersDefaultFocus(true, in: menuScope)
            Button(L("Add to queue"), action: addToQueue)
                .buttonStyle(MediaMenuRowStyle())
            Button(L("Cancel"), action: cancel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
        }
        .frame(maxWidth: 720, alignment: .leading)
        .padding(MediaTheme.railSpacing)
        .focusScope(menuScope)
        .focusSection()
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
                .onExitCommand { menuItem = nil }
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
