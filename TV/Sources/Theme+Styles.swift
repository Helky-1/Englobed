import EnglobeDCore
import SwiftUI

/// The white pill a hero's or title's main action is: `Play`, `Resume from …`.
struct PrimaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { _ in
            configuration.label
                .font(Theme.font(Theme.sm, .medium))
                .foregroundStyle(.black)
                .padding(.horizontal, Theme.px(20))
                .frame(height: Theme.px(48))
                .background(.white, in: Capsule())
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// An outlined pill beside the main one: `More info`, `Trailer`.
struct SecondaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.sm, .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.px(18))
                .frame(height: Theme.px(48))
                .background(focused ? Color.white.opacity(0.12) : Color.black.opacity(0.25), in: Capsule())
                .overlay { Capsule().stroke(Theme.gray700, lineWidth: Theme.px(1)) }
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// A gray pill for secondary actions (disconnect, clear, cancel) — et filtres sélectionnables.
struct SoftPillStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        SoftPillLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            selected: selected
        )
    }
}

private struct SoftPillLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        label
            .font(Theme.font(Theme.sm, .medium))
            .foregroundStyle(selected || focused ? Color.white : Theme.gray200)
            .padding(.horizontal, Theme.px(13))
            // Corps 28,5 pt : hauteur CSS 40 pour éviter la coupe verticale.
            .frame(height: Theme.px(40))
            .background(selected ? Color.white.opacity(0.18) : Theme.gray800, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(selected ? 0.28 : 0), lineWidth: Theme.px(1))
            }
            .focusLift(.button)
            .opacity(isPressed ? 0.8 : 1)
            .animation(Motion.selection(reduceMotion: reduceMotion), value: selected)
    }
}

/// Unified pill for section pickers, filter chips, and category selectors.
/// Combines the best of SoftPillStyle (Discover/YouTube) and SectionPillStyle (Music):
/// filled when current, ring at focus, smooth selection animation.
struct UnifiedPillStyle: ButtonStyle {
    var current = false

    func makeBody(configuration: Configuration) -> some View {
        UnifiedPillLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            current: current
        )
    }
}

private struct UnifiedPillLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let current: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        label
            .font(Theme.font(Theme.sm, .medium))
            .foregroundStyle(current || focused ? Color.white : Theme.gray400)
            .padding(.horizontal, Theme.px(20))
            .frame(height: Theme.px(44))
            .background(
                Color.white.opacity(current ? 0.14 : (focused ? 0.08 : 0.04)),
                in: Capsule()
            )
            .overlay {
                if focused {
                    Capsule()
                        .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                        .padding(-(Theme.ringWidth + Theme.ringOffset))
                }
            }
            .focusLift(.button, showsRing: false)
            .opacity(isPressed ? 0.8 : 1)
            .animation(Motion.selection(reduceMotion: reduceMotion), value: current)
    }
}

/// A round outlined icon button, as a title's actions are.
struct CircleIconStyle: ButtonStyle {
    var active = false
    /// Libellé 24 pt sous l’icône au focus (accessibilité TV).
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        CircleIconLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            active: active,
            caption: caption
        )
    }
}

private struct CircleIconLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let active: Bool
    let caption: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(spacing: Theme.px(6)) {
            label
                .font(Theme.symbol(18, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: Theme.px(40), height: Theme.px(40))
                .background {
                    Circle().fill(
                        active
                            ? Color.white.opacity(0.18)
                            : (focused ? Color.white.opacity(0.12) : Color.white.opacity(0.06))
                    )
                }
                .overlay {
                    Circle().stroke(Theme.gray700, lineWidth: Theme.px(1))
                }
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
        .opacity(isPressed ? 0.8 : 1)
        .animation(Motion.selection(reduceMotion: reduceMotion), value: active)
        .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
        .modifier(OptionalAccessibilityLabel(caption))
    }
}

private struct OptionalAccessibilityLabel: ViewModifier {
    let caption: String?
    init(_ caption: String?) { self.caption = caption }

    func body(content: Content) -> some View {
        if let caption {
            content.accessibilityLabel(Text(caption))
        } else {
            content
        }
    }
}

/// A picture that takes focus: the ring goes round it, outside, so none of it is hidden.
struct CardStyle: ButtonStyle {
    var radius: CGFloat = Theme.px(8)

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .focusLift(.card, radius: radius)
                .opacity(configuration.isPressed ? 0.85 : 1)
                // Au-dessus des voisines pendant le focusLift (grilles LazyVGrid serrées).
                .zIndex(focused ? 1 : 0)
        }
    }
}

/// A row in a list or sheet: a soft fill when focused, ringed.
struct RowStyle: ButtonStyle {
    var radius: CGFloat = Theme.px(12)
    /// Focus de la rangée (aide réglages). `nil` = comportement inchangé.
    var onFocus: ((Bool) -> Void)? = nil

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? Color.white.opacity(0.08) : Color.white.opacity(0.03),
                    in: .rect(cornerRadius: radius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(Color.white.opacity(0.08), lineWidth: Theme.px(1))
                }
                .focusLift(.row, radius: radius)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .onAppear { if focused { onFocus?(true) } }
                .onChange(of: focused) { _, on in onFocus?(on) }
        }
    }
}

/// Puce méta typée — évite `AnyView` (diff SwiftUI opaque).
enum MetaChip: Hashable, Identifiable {
    case text(String)
    case ratingBadge(String)
    case star(Double)

    var id: String {
        switch self {
        case .text(let value): return "t:\(value)"
        case .ratingBadge(let value): return "r:\(value)"
        case .star(let value): return "s:\(value)"
        }
    }
}

/// Dots between a title's facts: `2025 • ★ 8.3 • Drama, Crime`.
struct MetaLine: View {
    let chips: [MetaChip]

    var body: some View {
        HStack(spacing: Theme.px(10)) {
            // Une racine par chip (dot + label) — évite un nombre variable de vues dans le ForEach.
            ForEach(Array(chips.indices), id: \.self) { index in
                let chip = chips[index]
                HStack(spacing: Theme.px(10)) {
                    if index > 0 {
                        Circle().fill(Theme.gray500).frame(width: Theme.px(4), height: Theme.px(4))
                    }
                    chipView(chip)
                }
            }
        }
    }

    @ViewBuilder
    private func chipView(_ chip: MetaChip) -> some View {
        switch chip {
        case .text(let value):
            Text(value)
        case .ratingBadge(let value):
            Text(value)
                .font(Theme.font(Theme.xs))
                .padding(.horizontal, Theme.px(6))
                .padding(.vertical, Theme.px(1))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(4))
                        .stroke(.white.opacity(0.3), lineWidth: Theme.px(1))
                }
        case .star(let score):
            HStack(spacing: Theme.px(4)) {
                Image(systemName: "star.fill").foregroundStyle(Theme.star).font(Theme.symbol(12))
                Text(score, format: .number.precision(.fractionLength(1)))
            }
        }
    }
}

/// Barre de progression 0…100 — `scaleEffect` (pas de `GeometryReader` par cellule).
struct PlaybackProgressBar: View {
    /// Pourcentage 0…100.
    var progress: Double
    var height: CGFloat = Theme.px(4)
    var capsule = false

    private var fraction: CGFloat {
        CGFloat(min(max(progress / 100, 0), 1))
    }

    var body: some View {
        Group {
            if capsule {
                Capsule().fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Capsule().fill(Theme.brand500)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .clipShape(Capsule())
            } else {
                Rectangle().fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Theme.brand500)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .clipped()
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int((fraction * 100).rounded())) %"))
    }
}

/// The EnglobeD mark, white.
struct BrandLogo: View {
    var height: CGFloat = Theme.px(32)

    var body: some View {
        Image("Logo")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
    }
}
