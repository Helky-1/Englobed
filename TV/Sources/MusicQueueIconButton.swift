import SwiftUI

struct MusicQueueIconButton: View {
    let title: String
    let systemName: String
    let focusValue: MusicQueueFocus
    let focus: FocusState<MusicQueueFocus?>.Binding
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: systemName, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(MediaButtonStyle(kind: .secondary))
            .focused(focus, equals: focusValue)
            .accessibilityLabel(Text(title))
    }
}
