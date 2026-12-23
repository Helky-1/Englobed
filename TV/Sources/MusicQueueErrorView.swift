import SwiftUI

struct MusicQueueErrorView: View {
    let message: String
    let focus: FocusState<MusicQueueFocus?>.Binding
    let retry: () -> Void

    var body: some View {
        HStack(spacing: Theme.px(16)) {
            Text(message)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
            Button(L("Retry"), action: retry)
                .buttonStyle(SoftPillStyle())
                .focused(focus, equals: .retry)
        }
        .pagePadding()
    }
}
