import SwiftUI

struct RefonteCommandButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let style: RefonteCommandButtonStyle

    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(foregroundColor)
            .background { buttonBackground }
            .scaleEffect(scale)
            .shadow(
                color: focused ? Color.black.opacity(EnglobedTheme.Design.focusShadowOpacity) : .clear,
                radius: focused ? EnglobedTheme.Design.focusShadowRadius : 0,
                y: focused ? EnglobedTheme.Design.focusShadowY : 0
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
            .opacity(isEnabled ? 1 : (contrast == .increased ? 0.55 : 0.38))
            .zIndex(focused ? 1 : 0)
            .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: focused)
    }

    private var foregroundColor: Color {
        if style.appearance == .card || style.appearance == .destructive {
            return EnglobedTheme.Design.primaryText
        }
        return focused || style.appearance == .prominent
            ? EnglobedTheme.Design.ink
            : EnglobedTheme.Design.primaryText
    }

    private var scale: CGFloat {
        guard focused, !reduceMotion else { return 1 }
        return style.appearance == .card
            ? EnglobedTheme.Design.cardFocusScale
            : EnglobedTheme.Design.commandFocusScale
    }

    @ViewBuilder
    private var buttonBackground: some View {
        switch style.shape {
        case .capsule:
            shapeBackground(Capsule())
        case .circle:
            shapeBackground(Circle())
        case .rounded(let radius):
            shapeBackground(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }

    @ViewBuilder
    private func shapeBackground<S: Shape>(_ shape: S) -> some View {
        ZStack {
            if style.appearance != .card {
                if focused && style.appearance != .prominent && style.appearance != .destructive {
                    shape.fill(EnglobedTheme.Design.focus)
                } else {
                    switch style.appearance {
                    case .glass:
                        Color.clear.englobedGlass(shape: shape)
                    case .prominent:
                        shape.fill(EnglobedTheme.Design.focus)
                    case .destructive:
                        shape.fill(EnglobedDesign.liveFill)
                    case .surface:
                        shape.fill(EnglobedTheme.Design.opaqueSurface)
                    case .plain, .card:
                        Color.clear
                    }
                }

                if style.isSelected && !focused {
                    shape.fill(
                        reduceTransparency
                            ? EnglobedTheme.Design.opaqueSurface
                            : style.selectionColor.opacity(EnglobedDesign.selectionOpacity)
                    )
                }

                if style.showsBorder && !focused && style.appearance != .glass {
                    shape.stroke(borderColor, lineWidth: 1)
                }
            }
        }
    }

    private var borderColor: Color {
        if style.appearance == .destructive {
            return EnglobedDesign.live
        }
        if style.isSelected {
            return style.selectionColor
        }
        return Color.white.opacity(contrast == .increased ? 0.24 : 0.18)
    }
}
