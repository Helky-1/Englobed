import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Rows / chrome page

struct LiveTVCategoryRail: View {
    let categories: [IPTVCategory]
    @Binding var group: String

    var body: some View {
        ScrollView(.horizontal) {
            SectionPills(
                items: categories.map { category in
                    SectionPills.Item(id: category.id, title: category.name)
                },
                selectedID: group,
                prefersSelectedFocus: true,
                onSelect: { group = $0 }
            )
            .padding(.vertical, EnglobedTheme.Design.space16)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(maxWidth: .infinity)
        .focusSection()
    }
}

/// Rangée rail — fond blanc au focus, teinte si catégorie active hors focus.
struct LiveTVCategoryRowStyle: ButtonStyle {
    var selected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, selected: selected)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let selected: Bool

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                        .fill(focused ? Color.white : (selected ? Color.white.opacity(0.12) : Color.clear))
                )
                .scaleEffect(focused ? Motion.buttonFocusScale : 1)
                .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
        }
    }
}

/// Barre Guide / EPG / Refresh — catégories déplacées dans `LiveTVCategoryRail`.
struct LiveTVControlsBar: View {
    @Binding var guide: Bool
    @Binding var guideHours: Int
    @Binding var guideDayOffset: Int
    let guideHourOptions: [Int]
    let guideDayCaption: String
    let refreshDisabled: Bool
    let prefetchBusy: Bool
    let onRefresh: () -> Void

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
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

            if guide {
                Menu {
                    ForEach(guideHourOptions, id: \.self) { hours in
                        Button(L("%ld h", hours)) { guideHours = hours }
                    }
                } label: {
                    Label(L("%ld h", guideHours), systemImage: "clock")
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space16)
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

                Text(guideDayOffset > 0 ? guideDayCaption : " ")
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(guideDayOffset > 0 ? 1 : 0)
                    .accessibilityHidden(guideDayOffset == 0)
            }

            Spacer(minLength: 0)

            CircleGlassButton(
                label: L("Refresh"),
                systemImage: "arrow.clockwise",
                size: 64,
                isEnabled: !refreshDisabled,
                action: onRefresh
            )

            if prefetchBusy {
                ProgressView()
                    .tint(EnglobedTheme.Design.accent)
            }
        }
        .padding(.vertical, EnglobedTheme.Design.space8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }
}

/// En-tête statut catalogue / guide — pas de spinner plein écran si le disque est déjà affiché.
struct LiveTVStatusHeader: View {
    let channelCount: Int
    let allChannelsCount: Int
    let progress: IPTVLoadProgress?
    let prefetchBusy: Bool
    let guideCovered: Int
    let guideTotal: Int
    let catalogRefreshing: Bool
    let hasProviderErrors: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                Text(statusLine)
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if catalogRefreshing {
                    Text(L("Mise à jour…"))
                        .font(EnglobedTheme.Design.font(.caption2, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .padding(.horizontal, EnglobedTheme.Design.space16)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .background(EnglobedTheme.Design.opaqueSurface, in: Capsule())
                }
                Spacer(minLength: 0)
            }
            if hasProviderErrors {
                Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var statusLine: String {
        let count = max(channelCount, allChannelsCount)
        var parts: [String] = [L("%ld chaînes", count)]
        if let progress, progress.total > 0, !catalogRefreshing {
            parts.append(L("Chargement IPTV %ld/%ld", progress.finished, progress.total))
        }
        if prefetchBusy, guideTotal > 0 {
            parts.append(L("guide en cours (%ld/%ld)", guideCovered, guideTotal))
        }
        return parts.joined(separator: " · ")
    }
}

/// Carte centrée quand aucun fournisseur IPTV n’est configuré.
struct LiveTVEmptyProviderCard: View {
    let onAdd: () -> Void
    @Namespace private var scope

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space24) {
            Image(systemName: "tv.badge.plus")
                .font(EnglobedTheme.Design.icon(34, .medium))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .accessibilityHidden(true)
            Text(L("Ajoutez votre fournisseur IPTV"))
                .font(EnglobedTheme.Design.font(.title3, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("Scannez un QR depuis Réglages → IPTV pour connecter Xtream ou une playlist M3U. Les chaînes apparaîtront ici."))
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onAdd) {
                Text(L("Ajouter un fournisseur"))
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, 36)
                    .padding(.vertical, EnglobedTheme.Design.space16)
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
        .padding(EnglobedTheme.Design.space40)
        .frame(maxWidth: 760)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
        .focusSection()
    }
}
