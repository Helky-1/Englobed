import SwiftUI

struct MediaErrorView: View {
    let message: String
    let retryTitle: String
    let onRetry: () -> Void

    @FocusState private var retryFocused: Bool
    @Namespace private var scope

    var body: some View {
        HStack(alignment: .center, spacing: MediaTheme.contentSpacing) {
            Text(message)
                .font(MediaTheme.font(.body))
                .foregroundStyle(MediaTheme.error)
                .frame(maxWidth: 720, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button(retryTitle, action: onRetry)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused($retryFocused)
                .prefersDefaultFocus(true, in: scope)
        }
        .padding(MediaTheme.contentSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            MediaTheme.surface,
            in: .rect(cornerRadius: MediaTheme.rowCornerRadius)
        )
        .focusScope(scope)
        .focusSection()
    }
}
