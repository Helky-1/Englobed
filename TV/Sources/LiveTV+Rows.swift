import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Rows / chrome page

struct LiveTVCategoryRail: View {
    let categories: [IPTVCategory]
    @Binding var group: String
    @Namespace private var railScope

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(L("Categories"))
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(Theme.gray400)
                    .padding(.horizontal, Theme.px(14))
                    .padding(.bottom, Theme.px(4))

                ForEach(categories) { category in
                    Button {
                        group = category.id
                    } label: {
                        Text(category.name)
                            .font(Theme.font(Theme.base, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.px(14))
                            .padding(.vertical, Theme.px(12))
                    }
                    .buttonStyle(LiveTVCategoryRowStyle(selected: category.id == group))
                    .accessibilityLabel(Text(category.name))
                    .prefersDefaultFocus(category.id == group, in: railScope)
                }
            }
            .padding(.vertical, Theme.px(8))
            .padding(.leading, pageInset)
            .padding(.trailing, Theme.px(8))
        }
        .frame(width: Theme.px(240), alignment: .top)
        .frame(maxHeight: .infinity)
        .background(Theme.gray900.opacity(0.35))
        .focusScope(railScope)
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
        HStack(spacing: Theme.px(12)) {
            Button {
                guide.toggle()
            } label: {
                Label(guide ? L("List") : L("Guide"), systemImage: guide ? "list.bullet" : "calendar")
            }
            .buttonStyle(SoftPillStyle(selected: guide))

            if guide {
                // `Group` aplatit dans le HStack (évite un TupleView opaque / spacing cassé).
                // Jour précédent/suivant en icônes : panneau réduit par le rail catégories.
                Group {
                    Menu {
                        ForEach(guideHourOptions, id: \.self) { hours in
                            Button(L("%ld h", hours)) { guideHours = hours }
                        }
                    } label: {
                        Label(L("%ld h", guideHours), systemImage: "clock")
                    }
                    .buttonStyle(SoftPillStyle())

                    Button {
                        guideDayOffset = max(0, guideDayOffset - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(SoftPillStyle())
                    .disabled(guideDayOffset == 0)
                    .accessibilityLabel(L("Previous day"))

                    Button {
                        guideDayOffset += 1
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(L("Next day"))

                    // Empreinte stable : pas de retrait/insertion de vue quand le jour change.
                    Text(guideDayOffset > 0 ? guideDayCaption : " ")
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .opacity(guideDayOffset > 0 ? 1 : 0)
                        .accessibilityHidden(guideDayOffset == 0)
                }
            }

            Spacer(minLength: 0)

            Button(action: onRefresh) {
                Label(L("Refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SoftPillStyle())
            .disabled(refreshDisabled)

            if prefetchBusy {
                ProgressView()
            }
        }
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
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            HStack(spacing: Theme.px(12)) {
                Text(statusLine)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)
                if catalogRefreshing {
                    Text(L("Mise à jour…"))
                        .font(Theme.font(Theme.xs, .semibold))
                        .foregroundStyle(Theme.gray200)
                        .padding(.horizontal, Theme.px(10))
                        .padding(.vertical, Theme.px(4))
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                Spacer(minLength: 0)
            }
            if hasProviderErrors {
                Text(L("Certains fournisseurs IPTV ont échoué ; le reste du catalogue est disponible."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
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
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(spacing: Theme.px(20)) {
            Image(systemName: "tv.badge.plus")
                .font(Theme.symbol(48, weight: .medium))
                .foregroundStyle(Theme.gray300)
            Text(L("Ajoutez votre fournisseur IPTV"))
                .font(Theme.font(Theme.xl, .semibold))
                .multilineTextAlignment(.center)
            Text(L("Scannez un QR depuis Réglages → IPTV pour connecter Xtream ou une playlist M3U. Les chaînes apparaîtront ici."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(520))
            Button(L("Ajouter un fournisseur"), action: onAdd)
                .buttonStyle(PrimaryPillStyle())
                .focused($addFocused)
                .prefersDefaultFocus(true, in: scope)
        }
        .padding(Theme.px(40))
        .frame(maxWidth: Theme.px(640))
        .background(
            RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                .fill(Theme.gray900.opacity(0.85))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
        .onAppear { addFocused = true }
    }
}

/// Grille 4 colonnes — focus + scope locaux ; `Equatable` skippe le body si le parent invalide (rail ↑↓ / busy).
