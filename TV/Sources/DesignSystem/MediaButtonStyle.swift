import SwiftUI

struct MediaButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case selection(isCurrent: Bool)

        var minimumHeight: CGFloat {
            switch self {
            case .primary: return EnglobedTheme.Design.primaryControlHeight
            case .secondary, .selection: return EnglobedTheme.Design.controlHeight
            }
        }
    }

    let kind: Kind
    var cornerRadius: CGFloat = EnglobedTheme.Design.controlCornerRadius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(EnglobedTheme.Design.font(.body, .medium))
                .foregroundStyle(foregroundStyle)
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .frame(minHeight: kind.minimumHeight)
                .background(backgroundStyle(focused: focused), in: .rect(cornerRadius: cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(borderStyle, lineWidth: 1)
                }
                .mediaFocus(.button, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    private var foregroundStyle: Color {
        switch kind {
        case .primary:
            return EnglobedTheme.Design.ink
        case .secondary, .selection:
            return EnglobedTheme.Design.primaryText
        }
    }

    private func backgroundStyle(focused: Bool) -> Color {
        switch kind {
        case .primary:
            return EnglobedTheme.Design.primaryText
        case .secondary:
            return focused ? EnglobedTheme.Design.opaqueSurface : EnglobedTheme.Design.opaqueSurface
        case .selection(let isCurrent):
            if isCurrent {
                return reduceTransparency
                    ? EnglobedDesign.opaqueSurface
                    : EnglobedDesign.accent.opacity(EnglobedDesign.selectionOpacity)
            }
            return focused ? EnglobedTheme.Design.opaqueSurface : EnglobedTheme.Design.opaqueSurface
        }
    }

    private var borderStyle: Color {
        switch kind {
        case .primary:
            return .clear
        case .secondary:
            return EnglobedTheme.Design.border
        case .selection(let isCurrent):
            return isCurrent ? EnglobedTheme.Design.accent : EnglobedTheme.Design.border
        }
    }
}
