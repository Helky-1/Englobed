import SwiftUI

struct SkipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.base, .semibold))
                .foregroundStyle(focused ? .black : .white)
                .padding(.horizontal, Theme.px(18))
                .frame(height: Theme.px(44))
                .background(focused ? Color.white : Color.black.opacity(0.65), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(focused ? 0 : 0.4), lineWidth: Theme.px(1)) }
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

struct BigPlayStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(Theme.symbol(20, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: Theme.px(52), height: Theme.px(52))
                    .background { Circle().fill(.white) }
                    .focusLift(.button)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .modifier(PlayerControlA11yLabel(caption: caption))
        }
    }
}

struct ControlIconStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(Theme.symbol(22, weight: .regular))
                    .foregroundStyle(focused ? Color.white : Color.white.opacity(0.85))
                    .frame(width: Theme.px(44), height: Theme.px(44))
                    .background {
                        Circle().fill(focused ? Color.white.opacity(0.16) : .clear)
                    }
                    .focusRing(focused)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
            .modifier(PlayerControlA11yLabel(caption: caption))
        }
    }
}

struct PanelRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                        .fill(focused ? Color.white : Color.clear)
                )
        }
    }
}

struct PlayerControlA11yLabel: ViewModifier {
    let caption: String?
    func body(content: Content) -> some View {
        if let caption {
            content.accessibilityLabel(Text(caption))
        } else {
            content
        }
    }
}
