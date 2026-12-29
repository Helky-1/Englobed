import SwiftUI

struct PlayerCapsuleButton: View {
    let label: String
    var systemImage: String? = nil
    var prominent = false
    var plain = false
    var glassTransition: GlassEffectTransition = .identity
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: EnglobedTheme.Design.space8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(EnglobedTheme.Design.icon(30, .semibold))
                }
                Text(label)
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 36)
            .padding(.vertical, EnglobedTheme.Design.space16)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .capsule,
                appearance: appearance,
                showsBorder: false
            )
        )
        .glassEffectTransition(glassTransition)
        .accessibilityLabel(Text(label))
    }

    private var appearance: RefonteCommandButtonStyle.Appearance {
        if prominent { return .prominent }
        return plain ? .plain : .glass
    }
}

struct PlayerCircleTextButton: View {
    let text: String
    let label: String
    let focus: FocusState<PlayerFocus?>.Binding
    let focusValue: PlayerFocus
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(EnglobedTheme.Design.font(.caption2, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .frame(width: 80, height: 80)
        }
        .buttonStyle(RefonteCommandButtonStyle(shape: .circle, appearance: .glass, showsBorder: false))
        .focused(focus, equals: focusValue)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(text))
    }
}

struct PlayerFailureCard: View {
    let title: String
    let detail: String
    let code: String?
    let showsDetail: Bool
    let footer: String?
    let retry: () -> Void
    let back: () -> Void

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space24) {
            Text(title)
                .font(EnglobedTheme.Design.font(.title3, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if showsDetail, !detail.isEmpty {
                Text(detail)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let code, !code.isEmpty {
                Text(code)
                    .font(EnglobedTheme.Design.mono(.caption1, .medium))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }
            HStack(spacing: EnglobedTheme.Design.space16) {
                PlayerCapsuleButton(label: L("Try again"), prominent: true, action: retry)
                PlayerCapsuleButton(label: L("Back"), plain: true, action: back)
            }
            .focusSection()
            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(EnglobedTheme.Design.space40)
        .frame(maxWidth: 760)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
    }
}
