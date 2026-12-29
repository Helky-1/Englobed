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
            HStack(spacing: EnglobedDesign.space8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(EnglobedDesign.icon(30, .semibold))
                }
                Text(label)
                    .font(EnglobedDesign.font(.body, .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 36)
            .padding(.vertical, EnglobedDesign.space16)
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
                .font(EnglobedDesign.font(.caption2, .semibold))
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
        VStack(spacing: EnglobedDesign.space24) {
            Text(title)
                .font(EnglobedDesign.font(.title3, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if showsDetail, !detail.isEmpty {
                Text(detail)
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let code, !code.isEmpty {
                Text(code)
                    .font(EnglobedDesign.mono(.caption1, .medium))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }
            HStack(spacing: EnglobedDesign.space16) {
                PlayerCapsuleButton(label: L("Try again"), prominent: true, action: retry)
                PlayerCapsuleButton(label: L("Back"), plain: true, action: back)
            }
            .focusSection()
            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(EnglobedDesign.space40)
        .frame(maxWidth: 760)
        .background(
            EnglobedDesign.opaqueSurface,
            in: .rect(cornerRadius: EnglobedDesign.panelRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius, style: .continuous)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
    }
}
