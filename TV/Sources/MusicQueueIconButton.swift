import SwiftUI

struct MusicQueueIconButton: View {
    let title: String
    let systemName: String
    let focusValue: MusicQueueFocus
    let focus: FocusState<MusicQueueFocus?>.Binding
    let action: () -> Void

    var body: some View {
        CircleGlassButton(
            label: title,
            systemImage: systemName,
            appearance: .plain,
            size: 68,
            action: action
        )
        .focused(focus, equals: focusValue)
    }
}
