import SwiftUI

struct EnglobedMessageStateView: View {
    enum Kind: Equatable {
        case empty
        case error
        case offline

        var systemImage: String {
            switch self {
            case .empty: return "tray"
            case .error: return "exclamationmark.triangle"
            case .offline: return "wifi.slash"
            }
        }
    }

    let kind: Kind
    let message: String
    let title: String?
    let actionTitle: String?
    let onAction: (() -> Void)?
    var isActionEnabled = true

    @Namespace private var scope
    @FocusState private var actionFocused: Bool

    init(
        kind: Kind,
        message: String,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil,
        isActionEnabled: Bool = true,
        title: String? = nil
    ) {
        self.kind = kind
        self.message = message
        self.title = title
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.isActionEnabled = isActionEnabled
    }

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space24) {
            Image(systemName: kind.systemImage)
                .font(EnglobedTheme.Design.icon(34, .regular))
                .foregroundStyle(kind == .error ? EnglobedTheme.Design.error : EnglobedTheme.Design.tertiaryText)
                .accessibilityHidden(true)
            if let title {
                Text(title)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(message)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .capsule,
                            appearance: .glass,
                            showsBorder: false
                        )
                    )
                    .disabled(!isActionEnabled)
                    .focused($actionFocused)
                    .prefersDefaultFocus(true, in: scope)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(EnglobedTheme.Design.space64)
        .focusScope(scope)
        .focusSection()
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Vide") {
    EnglobedMessageStateView(
        kind: .empty,
        message: RefonteDemoData.empty,
        actionTitle: RefonteDemoData.retry,
        onAction: {}
    )
    .background(EnglobedTheme.Design.background)
}

#Preview("Erreur") {
    EnglobedMessageStateView(
        kind: .error,
        message: RefonteDemoData.error,
        actionTitle: RefonteDemoData.retry,
        onAction: {}
    )
    .background(EnglobedTheme.Design.background)
}

#Preview("Hors ligne") {
    EnglobedMessageStateView(kind: .offline, message: RefonteDemoData.offline)
        .background(EnglobedTheme.Design.background)
}

#Preview("Action indisponible") {
    EnglobedMessageStateView(
        kind: .error,
        message: RefonteDemoData.error,
        actionTitle: RefonteDemoData.retry,
        onAction: {},
        isActionEnabled: false
    )
    .background(EnglobedTheme.Design.background)
}
#endif
