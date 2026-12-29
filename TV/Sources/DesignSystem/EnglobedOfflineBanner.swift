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
        HStack(spacing: EnglobedDesign.space16) {
            Image(systemName: "wifi.slash")
                .font(EnglobedDesign.icon(32, .regular))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .accessibilityHidden(true)
            Text(message)
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: EnglobedDesign.space16)
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.bordered)
                    .tint(EnglobedDesign.focus)
            }
        }
        .padding(EnglobedDesign.space24)
        .frame(maxWidth: .infinity)
        .background(
            EnglobedDesign.opaqueSurface,
            in: .rect(cornerRadius: EnglobedDesign.thumbnailRadius)
        )
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Message") {
    EnglobedOfflineBanner(message: RefonteDemoData.offline)
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Action") {
    EnglobedOfflineBanner(message: RefonteDemoData.offline, actionTitle: RefonteDemoData.retry, onAction: {})
        .padding()
        .background(EnglobedDesign.background)
}
#endif
