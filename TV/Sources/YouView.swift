import EnglobeDCore
import StremioKit
import SwiftUI

/// L'onglet « Vous » : le compte signé, puis Favoris / Activité.
/// Le compte lui-même reste dans Réglages > Compte.
/// YouView possède l'unique ScrollView vertical : titre, compte, pilules et
/// contenu défilent ensemble (les sections sont des vues de contenu).
struct YouView: View {
    enum Section: String, CaseIterable, Identifiable {
        case favourites, activity

        var id: String { rawValue }

        var title: String {
            switch self {
            case .favourites: return L("Favourites")
            case .activity: return L("Activity")
            }
        }
    }

    @Environment(Session.self) private var session
    @State private var section: Section
    /// Les données des deux sections vivent ici : changer de section ne recharge pas à vide.
    @State private var favoritesModel = YouFavoritesModel()
    @State private var activityModel = YouActivityModel()

    init() {
        let saved = Preferences.string(.youSection).flatMap(Section.init(rawValue:))
        _section = State(initialValue: saved ?? .favourites)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                    RefontePageTitle(text: L("You"))
                    if let name = session.userName ?? session.userEmail, !name.isEmpty {
                        Text(name)
                            .font(EnglobedDesign.font(.callout))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                SectionPills(
                    items: Section.allCases.map { SectionPills.Item(id: $0.id, title: $0.title) },
                    selectedID: section.id,
                    prefersSelectedFocus: true,
                    onSelect: { id in
                        guard let next = Section(rawValue: id) else { return }
                        section = next
                        Preferences.set(next.rawValue, for: .youSection)
                    }
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
                content
            }
            .padding(.bottom, Theme.px(64))
        }
        .edgeToEdge()
        .pagePadding()
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .favourites:
            FavouritesView(model: favoritesModel)
        case .activity:
            ActivityView(model: activityModel)
        }
    }
}
