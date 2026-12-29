import SwiftUI

struct SourceBadge: View {
    enum Kind: Equatable {
        case neutral
        case live
        case accent
    }

    let text: String?
    var systemImage: String? = nil
    var kind: Kind = .neutral
    var capsule = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: EnglobedDesign.space8) {
            if kind == .live {
                Circle()
                    .fill(EnglobedDesign.primaryText)
                    .frame(width: EnglobedDesign.badgeDotSize, height: EnglobedDesign.badgeDotSize)
                    .accessibilityHidden(true)
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .font(EnglobedDesign.icon(EnglobedDesign.badgeIconSize, .semibold))
                    .accessibilityHidden(true)
            }
            if let text, !text.isEmpty {
                Text(text)
                    .font(EnglobedDesign.font(.caption2, .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(kind == .accent ? EnglobedDesign.onAccent : EnglobedDesign.primaryText)
        .padding(.horizontal, EnglobedDesign.badgeHorizontalPadding)
        .padding(.vertical, EnglobedDesign.badgeVerticalPadding)
        .background {
            if capsule {
                Capsule().fill(backgroundColor)
            } else {
                RoundedRectangle(cornerRadius: EnglobedDesign.badgeRadius, style: .continuous)
                    .fill(backgroundColor)
            }
        }
    }

    private var backgroundColor: Color {
        switch kind {
        case .neutral:
            return reduceTransparency ? EnglobedDesign.opaqueBadgeBackground : EnglobedDesign.badgeBackground
        case .live:
            return reduceTransparency ? EnglobedDesign.liveFill : EnglobedDesign.liveBadgeBackground
        case .accent:
            return reduceTransparency ? EnglobedDesign.accent : EnglobedDesign.accentBadgeBackground
        }
    }
}

#if DEBUG
#Preview("Badges") {
    VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
        SourceBadge(text: RefonteDemoData.duration)
        SourceBadge(text: RefonteDemoData.live, kind: .live)
        SourceBadge(
            text: RefonteDemoData.selected,
            systemImage: "checkmark",
            kind: .accent,
            capsule: true
        )
    }
    .padding()
    .background(EnglobedDesign.background)
}
#endif
