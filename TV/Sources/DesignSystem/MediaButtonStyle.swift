import SwiftUI

struct MediaButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case selection(isCurrent: Bool)

        var minimumHeight: CGFloat {
            switch self {
            case .primary: return MediaTheme.primaryControlHeight
            case .secondary, .selection: return MediaTheme.controlHeight
            }
        }
    }

    let kind: Kind
    var cornerRadius: CGFloat = MediaTheme.controlCornerRadius

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(MediaTheme.font(.body, .medium))
                .foregroundStyle(foregroundStyle)
                .padding(.horizontal, MediaTheme.controlHorizontalPadding)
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
            return MediaTheme.textOnPrimary
        case .secondary, .selection:
            return MediaTheme.textPrimary
        }
    }

    private func backgroundStyle(focused: Bool) -> Color {
        switch kind {
        case .primary:
            return MediaTheme.textPrimary
        case .secondary:
            return focused ? MediaTheme.surfaceElevated : MediaTheme.surface
        case .selection(let isCurrent):
            if isCurrent { return MediaTheme.accent.opacity(0.22) }
            return focused ? MediaTheme.surfaceElevated : MediaTheme.surface
        }
    }

    private var borderStyle: Color {
        switch kind {
        case .primary:
            return .clear
        case .secondary:
            return MediaTheme.border
        case .selection(let isCurrent):
            return isCurrent ? MediaTheme.accent : MediaTheme.border
        }
    }
}
