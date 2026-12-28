import SwiftUI

struct MusicQueueErrorView: View {
    let message: String
    let focus: FocusState<MusicQueueFocus?>.Binding
    let retry: () -> Void

    var body: some View {
        ListRow(
            title: message,
            systemImage: "exclamationmark.triangle",
            action: retry
        )
        .focused(focus, equals: .retry)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
}
