import SwiftUI

struct MediaErrorView: View {
    let message: String
    let retryTitle: String
    let onRetry: () -> Void
    var systemImage = "exclamationmark.triangle"

    @FocusState private var retryFocused: Bool
    @Namespace private var scope

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedDesign.space16) {
            Image(systemName: systemImage)
                .font(EnglobedDesign.icon(32))
                .foregroundStyle(EnglobedDesign.error)
                .accessibilityHidden(true)
            Text(message)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .frame(maxWidth: 720, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button(retryTitle, action: onRetry)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused($retryFocused)
                .prefersDefaultFocus(true, in: scope)
        }
        .padding(EnglobedDesign.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            EnglobedDesign.opaqueSurface,
            in: .rect(cornerRadius: EnglobedDesign.rowCornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.rowCornerRadius, style: .continuous)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
        .focusScope(scope)
        .focusSection()
    }
}

#if DEBUG
#Preview("Erreur") {
    MediaErrorView(
        message: RefonteDemoData.error,
        retryTitle: RefonteDemoData.retry,
        onRetry: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Hors ligne") {
    MediaErrorView(
        message: RefonteDemoData.offline,
        retryTitle: RefonteDemoData.retry,
        onRetry: {},
        systemImage: "wifi.slash"
    )
    .padding()
    .background(EnglobedDesign.background)
}
#endif
