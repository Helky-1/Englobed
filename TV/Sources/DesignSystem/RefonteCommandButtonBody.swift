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
        Group {
            if showsGlassOnLabel {
                glassedLabel
            } else {
                labelWithBackground
            }
        }
        .scaleEffect(scale)
        .shadow(
            color: focused ? Color.black.opacity(EnglobedDesign.focusShadowOpacity) : .clear,
            radius: focused ? EnglobedDesign.focusShadowRadius : 0,
            y: focused ? EnglobedDesign.focusShadowY : 0
        )
        .opacity(configuration.isPressed ? 0.72 : 1)
        .opacity(isEnabled ? 1 : (contrast == .increased ? 0.55 : 0.38))
        .zIndex(focused ? 1 : 0)
        .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: focused)
    }

    private var showsGlassOnLabel: Bool {
        style.appearance == .glass && !focused
    }

    private var labelWithBackground: some View {
        configuration.label
            .foregroundStyle(foregroundColor)
            .background { buttonBackground }
    }

    @ViewBuilder
    private var glassedLabel: some View {
        switch style.shape {
        case .capsule:
            labelWithBackground.englobedGlass(shape: Capsule())
        case .circle:
            labelWithBackground.englobedGlass(shape: Circle())
        case .rounded(let radius):
            labelWithBackground.englobedGlass(
                shape: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
        }
    }

    private var foregroundColor: Color {
        if style.appearance == .destructive {
            return EnglobedDesign.primaryText
        }
        return focused || style.appearance == .prominent
            ? EnglobedDesign.ink
            : EnglobedDesign.primaryText
    }

    private var scale: CGFloat {
        guard focused, !reduceMotion else { return 1 }
        return EnglobedDesign.commandFocusScale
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
            if focused && style.appearance != .prominent && style.appearance != .destructive {
                shape.fill(EnglobedDesign.focus)
            } else {
                switch style.appearance {
                case .glass:
                    Color.clear
                case .prominent:
                    shape.fill(EnglobedDesign.focus)
                case .destructive:
                    shape.fill(EnglobedDesign.liveFill)
                case .surface:
                    shape.fill(EnglobedDesign.opaqueSurface)
                case .plain:
                    Color.clear
                }
            }

            if style.isSelected && !focused {
                shape.fill(
                    reduceTransparency
                        ? EnglobedDesign.opaqueSurface
                        : style.selectionColor.opacity(EnglobedDesign.selectionOpacity)
                )
            }

            if style.showsBorder && !focused && style.appearance != .glass {
                shape.stroke(borderColor, lineWidth: 1)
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
