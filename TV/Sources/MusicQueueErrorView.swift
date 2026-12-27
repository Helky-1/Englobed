import SwiftUI

struct MusicQueueErrorView: View {
    let message: String
    let focus: FocusState<MusicQueueFocus?>.Binding
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: MediaTheme.contentSpacing) {
            Text(message)
                .font(MediaTheme.font(.body))
                .foregroundStyle(MediaTheme.error)
                .frame(maxWidth: 720, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button(L("Retry"), action: retry)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused(focus, equals: .retry)
        }
        .padding(MediaTheme.contentSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            MediaTheme.surface,
            in: .rect(cornerRadius: MediaTheme.rowCornerRadius)
        )
        .pagePadding()
        .focusSection()
    }
}
