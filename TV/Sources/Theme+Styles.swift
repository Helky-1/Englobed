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
            .font(EnglobedDesign.font(.callout, .medium))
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
                        Capsule().fill(EnglobedDesign.accent)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .clipShape(Capsule())
            } else {
                Rectangle().fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(EnglobedDesign.accent)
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
