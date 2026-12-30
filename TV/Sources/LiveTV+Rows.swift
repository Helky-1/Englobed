import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Rows / chrome page

struct LiveTVCategoryRail: View {
    let categories: [IPTVCategory]
    @Binding var group: String

    var body: some View {
        SectionPills(
            items: categories.map { category in
                SectionPills.Item(id: category.id, title: category.name)
            },
            selectedID: group,
            prefersSelectedFocus: true,
            onSelect: { group = $0 }
        )
        .padding(.vertical, EnglobedDesign.space16)
        .padding(.leading, EnglobedDesign.space24)
        .frame(maxWidth: .infinity)
        .focusSection()
    }
}

/// Focus violet des contrôles Direct (pilules, boutons icône, menu d'heures) —
/// exception aux styles de focus natifs, documentée dans `docs/design-regles.md`.
struct LiveTVChromeButtonStyle: ButtonStyle {
    enum Shape {
        case capsule
        case circle
        case rounded(CGFloat)
    }

    let shape: Shape

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var shapeView: AnyShape {
        switch shape {
        case .capsule: AnyShape(Capsule())
        case .circle: AnyShape(Circle())
        case .rounded(let radius):
            AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }

    private var focusFill: AnyShapeStyle {
        reduceTransparency
            ? AnyShapeStyle(LiveTVStyle.focusSolid)
            : AnyShapeStyle(LiveTVStyle.focusBackgroundGradient)
    }

    func makeBody(configuration: Configuration) -> some View {
        let focused = configuration.isFocused
        let scale: CGFloat = {
            if configuration.isPressed { return LiveTVStyle.pressedScale }
            if focused, !reduceMotion { return LiveTVStyle.focusScale }
            return 1
        }()
        configuration.label
            .background {
                if focused {
                    shapeView.fill(focusFill)
                }
            }
            .overlay {
                shapeView.strokeBorder(
                    focused ? LiveTVStyle.focusBorder : Color.clear,
                    lineWidth: LiveTVStyle.focusBorderWidth
                )
            }
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : .easeOut(duration: Motion.fast), value: scale)
    }
}

/// Bouton icône rond Direct (Actualiser, chevrons du guide) au focus violet.
struct LiveTVIconButton: View {
    let label: String
    let systemImage: String
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(EnglobedDesign.icon(30, .semibold))
                .foregroundStyle(LiveTVStyle.textPrimary)
                .frame(width: 64, height: 64)
                .contentShape(Circle())
        }
        .buttonStyle(LiveTVChromeButtonStyle(shape: .circle))
        .disabled(!isEnabled)
        .accessibilityLabel(Text(label))
    }
}

/// Pilules « Liste » / « Guide » : pilule active en dégradé violet, focus violet.
struct LiveTVViewPills: View {
    @Binding var guide: Bool

    var body: some View {
        HStack(spacing: EnglobedDesign.space8) {
            pill(title: L("List"), systemImage: "list.bullet", active: !guide) { guide = false }
            pill(title: L("Guide"), systemImage: "calendar", active: guide) { guide = true }
        }
        .focusSection()
    }

    private func pill(
        title: String,
        systemImage: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Focused { focused in
                let tint = (active || focused) ? LiveTVStyle.textPrimary : LiveTVStyle.textSecondary
                return HStack(spacing: EnglobedDesign.space8) {
                    Image(systemName: systemImage)
                        .font(EnglobedDesign.icon(30, .semibold))
                    Text(title)
                        .font(EnglobedDesign.font(.caption1, .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 30)
                .padding(.vertical, 13)
                .background {
                    if active {
                        Capsule().fill(LiveTVStyle.activePillGradient)
                    }
                }
                .contentShape(Capsule())
            }
        }
        .buttonStyle(LiveTVChromeButtonStyle(shape: .capsule))
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

struct LiveTVHeaderBar: View {
    /// « Nom de la catégorie · N chaînes ».
    let subtitle: String
    @Binding var guide: Bool
    @Binding var guideHours: Int
    @Binding var guideDayOffset: Int
    let guideHourOptions: [Int]
    let guideDayCaption: String
    let refreshDisabled: Bool
    let prefetchBusy: Bool
    let onRefresh: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedDesign.space16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Direct"))
                    .font(EnglobedDesign.font(.title2, .bold))
                    .foregroundStyle(LiveTVStyle.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(subtitle)
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(LiveTVStyle.textSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: EnglobedDesign.space16) {
                if guide {
                    guideWindowControls
                }
                LiveTVViewPills(guide: $guide)
                LiveTVIconButton(
                    label: L("Refresh"),
                    systemImage: "arrow.clockwise",
                    isEnabled: !refreshDisabled,
                    action: onRefresh
                )
                // Indicateur d'activité simple — plus de texte « guide en cours (x/y) ».
                if prefetchBusy {
                    ProgressView()
                        .tint(LiveTVStyle.progress)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)
        }
        .padding(.vertical, EnglobedDesign.space8)
        .frame(maxWidth: .infinity)
        .focusSection()
    }

    @ViewBuilder
    private var guideWindowControls: some View {
        Menu {
            ForEach(guideHourOptions, id: \.self) { hours in
                Button(L("%ld h", hours)) { guideHours = hours }
            }
        } label: {
            Label(L("%ld h", guideHours), systemImage: "clock")
                .font(EnglobedDesign.font(.body, .semibold))
                .foregroundStyle(LiveTVStyle.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.vertical, EnglobedDesign.space16)
                .contentShape(RoundedRectangle(cornerRadius: EnglobedDesign.controlCornerRadius, style: .continuous))
        }
        .buttonStyle(
            LiveTVChromeButtonStyle(shape: .rounded(EnglobedDesign.controlCornerRadius))
        )

        LiveTVIconButton(
            label: L("Previous day"),
            systemImage: "chevron.left",
            isEnabled: guideDayOffset > 0,
            action: { guideDayOffset = max(0, guideDayOffset - 1) }
        )
        LiveTVIconButton(
            label: L("Next day"),
            systemImage: "chevron.right",
            action: { guideDayOffset += 1 }
        )

        if guideDayOffset > 0 {
            Text(guideDayCaption)
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(LiveTVStyle.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct LiveTVStatusHeader: View {
    let catalogRefreshing: Bool
    let hasProviderErrors: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
            if catalogRefreshing {
                Text(L("Mise à jour…"))
                    .font(EnglobedDesign.font(.caption2, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .padding(.horizontal, EnglobedDesign.space16)
                    .padding(.vertical, EnglobedDesign.space8)
                    .background(EnglobedDesign.opaqueSurface, in: Capsule())
            }
            if hasProviderErrors {
                Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("En-tête Direct — guide") {
    @State var guide = true
    @State var guideHours = 12
    @State var guideDayOffset = 1

    LiveTVHeaderBar(
        subtitle: "Sport · 12 chaînes",
        guide: $guide,
        guideHours: $guideHours,
        guideDayOffset: $guideDayOffset,
        guideHourOptions: [6, 12, 24],
        guideDayCaption: "übermorgen",
        refreshDisabled: false,
        prefetchBusy: true,
        onRefresh: {}
    )
    .padding()
    .background(LiveTVStyle.backgroundSolid)
}
#endif

/// Carte centrée quand aucun fournisseur IPTV n’est configuré.
struct LiveTVEmptyProviderCard: View {
    let onAdd: () -> Void
    @Namespace private var scope

    var body: some View {
        VStack(spacing: EnglobedDesign.space24) {
            Image(systemName: "tv.badge.plus")
                .font(EnglobedDesign.icon(34, .medium))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .accessibilityHidden(true)
            Text(L("Ajoutez votre fournisseur IPTV"))
                .font(EnglobedDesign.font(.title3, .semibold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("Scannez un QR depuis Réglages → IPTV pour connecter Xtream ou une playlist M3U. Les chaînes apparaîtront ici."))
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onAdd) {
                Text(L("Ajouter un fournisseur"))
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, 36)
                    .padding(.vertical, EnglobedDesign.space16)
            }
            .buttonStyle(
                RefonteCommandButtonStyle(
                    shape: .capsule,
                    appearance: .prominent,
                    showsBorder: false
                )
            )
            .prefersDefaultFocus(true, in: scope)
        }
        .padding(EnglobedDesign.space40)
        .frame(maxWidth: 760)
        .background(
            EnglobedDesign.opaqueSurface,
            in: .rect(cornerRadius: EnglobedDesign.panelRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
        .focusSection()
    }
}
