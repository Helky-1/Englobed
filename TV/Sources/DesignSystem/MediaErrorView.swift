import SwiftUI

struct MediaErrorView: View {
    let message: String
    let retryTitle: String
    let onRetry: () -> Void

    @FocusState private var retryFocused: Bool
    @Namespace private var scope

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
            Text(message)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.error)
                .frame(maxWidth: 720, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button(retryTitle, action: onRetry)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused($retryFocused)
                .prefersDefaultFocus(true, in: scope)
        }
        .padding(EnglobedTheme.Design.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.rowCornerRadius)
        )
        .focusScope(scope)
        .focusSection()
    }
}
