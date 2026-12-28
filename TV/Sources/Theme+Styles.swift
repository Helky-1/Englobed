import EnglobeDCore
import SwiftUI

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
