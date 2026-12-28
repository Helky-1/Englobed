import SwiftUI

struct EnglobedOfflineBanner: View {
    let message: String
    let actionTitle: String?
    let onAction: (() -> Void)?

    init(message: String, actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        self.message = message
        self.actionTitle = actionTitle
        self.onAction = onAction
    }

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Image(systemName: "wifi.slash")
                .font(EnglobedTheme.Design.icon(32, .regular))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .accessibilityHidden(true)
            Text(message)
                .font(EnglobedTheme.Design.font(.caption1))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: EnglobedTheme.Design.space16)
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.bordered)
                    .tint(EnglobedTheme.Design.focus)
            }
        }
        .padding(EnglobedTheme.Design.space24)
        .frame(maxWidth: .infinity)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
        )
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Message") {
    EnglobedOfflineBanner(message: RefonteDemoData.offline)
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Action") {
    EnglobedOfflineBanner(message: RefonteDemoData.offline, actionTitle: RefonteDemoData.retry, onAction: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
