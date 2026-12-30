import SwiftUI

struct QualityBadge: View {
    let text: String
    /// `false` sur l'écran Direct : le badge ne passe pas en encre sombre au focus
    /// (illisible sur le fond violet) et garde son rendu de repos.
    var invertsOnFocus: Bool = true

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var isProminent: Bool {
        text == "4K" || text == "Dolby Vision"
    }

    private var showsFocusInversion: Bool { isFocused && invertsOnFocus }

    var body: some View {
        Text(text)
            .font(EnglobedDesign.font(.caption1, .bold))
            .foregroundStyle(foregroundColor)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, EnglobedDesign.badgeHorizontalPadding)
            .frame(height: EnglobedDesign.qualityBadgeHeight)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: EnglobedDesign.badgeRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedDesign.badgeRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            }
            .accessibilityElement()
            .accessibilityLabel(Text(text))
    }

    private var foregroundColor: Color {
        if showsFocusInversion { return isProminent ? Color.white : EnglobedDesign.ink }
        return isProminent ? EnglobedDesign.ink : EnglobedDesign.primaryText
    }

    private var backgroundColor: Color {
        if showsFocusInversion { return isProminent ? EnglobedDesign.ink : .clear }
        if isProminent { return Color.white }
        return reduceTransparency ? EnglobedDesign.opaqueSurface : .clear
    }

    private var borderColor: Color {
        let opacity = contrast == .increased ? 0.75 : 0.38
        if showsFocusInversion {
            return isProminent ? EnglobedDesign.ink : EnglobedDesign.ink.opacity(opacity)
        }
        return isProminent ? Color.white : Color.white.opacity(opacity)
    }
}

#if DEBUG
#Preview("Badges qualité") {
    HStack(spacing: EnglobedDesign.space8) {
        QualityBadge(text: "4K")
        QualityBadge(text: "Dolby Vision")
        QualityBadge(text: "HDR10+")
        QualityBadge(text: "REMUX")
        QualityBadge(text: "HEVC")
    }
    .padding()
    .background(EnglobedDesign.background)
}
#endif
