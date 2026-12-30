import EnglobeDCore
import IPTVKit
import SwiftUI

// MARK: - Menu des catégories (colonne gauche, masquable)

/// Colonne des catégories (320 pt) : bouton « Masquer », puis Récentes (si non vide),
/// Toutes les chaînes et les catégories de la playlist. Le focus seul ne change pas
/// de catégorie : il faut un clic. Sélection = fond violet à 32 %, focus = chrome violet.
struct LiveTVCategoryMenu: View {
    let categories: [IPTVCategory]
    @Binding var group: String
    var focusedCategoryId: FocusState<String?>.Binding
    let onHide: () -> Void

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 8) {
                hideButton
                ForEach(categories) { category in
                    categoryRow(category)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(width: LiveTVStyle.menuWidth)
        .focusSection()
        .defaultFocus(focusedCategoryId, group)
    }

    private var hideButton: some View {
        Button(action: onHide) {
            Label(L("Hide"), systemImage: "sidebar.left")
                .font(EnglobedDesign.font(.caption1, .semibold))
                .foregroundStyle(LiveTVStyle.textSecondary)
                .frame(maxWidth: .infinity, minHeight: LiveTVStyle.menuRowMinHeight, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(RoundedRectangle(cornerRadius: LiveTVStyle.menuRowRadius, style: .continuous))
        }
        .buttonStyle(LiveTVChromeButtonStyle(shape: .rounded(LiveTVStyle.menuRowRadius)))
    }

    private func categoryRow(_ category: IPTVCategory) -> some View {
        let selected = category.id == group
        return Button(action: { group = category.id }) {
            Focused { focused in
                let tint = (selected || focused) ? LiveTVStyle.textPrimary : LiveTVStyle.textSecondary
                return Text(category.name)
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(tint)
                    // Jamais coupé : le nom long passe sur plusieurs lignes, la ligne grandit.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: LiveTVStyle.menuRowMinHeight,
                        alignment: .leading
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: LiveTVStyle.menuRowRadius, style: .continuous)
                                .fill(LiveTVStyle.categorySelected)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: LiveTVStyle.menuRowRadius, style: .continuous))
            }
        }
        .buttonStyle(LiveTVChromeButtonStyle(shape: .rounded(LiveTVStyle.menuRowRadius)))
        .focused(focusedCategoryId, equals: category.id)
        .accessibilityLabel(Text(category.name))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// Poignée affichée quand le menu est masqué (72 pt) : un clic réaffiche le menu
/// et donne le focus à la catégorie sélectionnée.
struct LiveTVCategoryMenuHandle: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "sidebar.right")
                .font(EnglobedDesign.icon(34, .semibold))
                .foregroundStyle(LiveTVStyle.textSecondary)
                .frame(width: LiveTVStyle.menuHandleWidth)
                .frame(maxHeight: .infinity)
                .contentShape(RoundedRectangle(cornerRadius: LiveTVStyle.menuRowRadius, style: .continuous))
        }
        .buttonStyle(LiveTVChromeButtonStyle(shape: .rounded(LiveTVStyle.menuRowRadius)))
        .accessibilityLabel(Text(L("Show categories")))
    }
}
