import SwiftUI

struct MediaButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case selection(isCurrent: Bool)

        var minimumHeight: CGFloat {
            switch self {
            case .primary: return EnglobedDesign.primaryControlHeight
            case .secondary, .selection: return EnglobedDesign.controlHeight
            }
        }
    }

    let kind: Kind
    var cornerRadius: CGFloat = EnglobedDesign.controlCornerRadius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(EnglobedDesign.font(.body, .medium))
                .foregroundStyle(foregroundStyle)
                .padding(.horizontal, EnglobedDesign.space24)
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
            return EnglobedDesign.ink
        case .secondary, .selection:
            return EnglobedDesign.primaryText
        }
    }

    private func backgroundStyle(focused: Bool) -> Color {
        switch kind {
        case .primary:
            return EnglobedDesign.primaryText
        case .secondary:
            return focused ? EnglobedDesign.opaqueSurface : EnglobedDesign.opaqueSurface
        case .selection(let isCurrent):
            if isCurrent {
                return reduceTransparency
                    ? EnglobedDesign.opaqueSurface
                    : EnglobedDesign.accent.opacity(EnglobedDesign.selectionOpacity)
            }
            return focused ? EnglobedDesign.opaqueSurface : EnglobedDesign.opaqueSurface
        }
    }

    private var borderStyle: Color {
        switch kind {
        case .primary:
            return .clear
        case .secondary:
            return EnglobedDesign.border
        case .selection(let isCurrent):
            return isCurrent ? EnglobedDesign.accent : EnglobedDesign.border
        }
    }
}
