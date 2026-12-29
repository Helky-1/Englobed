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

struct LiveTVHeaderBar: View {
    let statusLine: String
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
            Text(L("Live TV"))
                .font(EnglobedDesign.font(.title2, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            Text(statusLine)
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .monospacedDigit()
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: EnglobedDesign.space16) {
                if guide {
                    Menu {
                        ForEach(guideHourOptions, id: \.self) { hours in
                            Button(L("%ld h", hours)) { guideHours = hours }
                        }
                    } label: {
                        Label(L("%ld h", guideHours), systemImage: "clock")
                            .font(EnglobedDesign.font(.body, .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, EnglobedDesign.space24)
                            .padding(.vertical, EnglobedDesign.space16)
                    }
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .capsule,
                            appearance: .glass,
                            showsBorder: false
                        )
                    )

                    CircleGlassButton(
                        label: L("Previous day"),
                        systemImage: "chevron.left",
                        size: 64,
                        isEnabled: guideDayOffset > 0,
                        action: { guideDayOffset = max(0, guideDayOffset - 1) }
                    )
                    CircleGlassButton(
                        label: L("Next day"),
                        systemImage: "chevron.right",
                        size: 64,
                        action: { guideDayOffset += 1 }
                    )

                    if guideDayOffset > 0 {
                        Text(guideDayCaption)
                            .font(EnglobedDesign.font(.caption1))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                SectionPills(
                    items: [
                        SectionPills.Item(
                            id: "list",
                            title: L("List"),
                            accessorySystemImage: "list.bullet"
                        ),
                        SectionPills.Item(
                            id: "guide",
                            title: L("Guide"),
                            accessorySystemImage: "calendar"
                        ),
                    ],
                    selectedID: guide ? "guide" : "list",
                    onSelect: { guide = $0 == "guide" }
                )
                .fixedSize(horizontal: true, vertical: false)

                CircleGlassButton(
                    label: L("Refresh"),
                    systemImage: "arrow.clockwise",
                    size: 64,
                    isEnabled: !refreshDisabled,
                    action: onRefresh
                )

                if prefetchBusy {
                    ProgressView()
                        .tint(EnglobedDesign.accent)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)
        }
        .padding(.vertical, EnglobedDesign.space8)
        .frame(maxWidth: .infinity)
        .focusSection()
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
#Preview("En-tête TV — allemand") {
    @State var guide = true
    @State var guideHours = 12
    @State var guideDayOffset = 1

    LiveTVHeaderBar(
        statusLine: "5.771 Sender · IPTV 10/20 · EPG (2/10)",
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
    .background(EnglobedDesign.background)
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
