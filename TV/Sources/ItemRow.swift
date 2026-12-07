import EnglobeDCore
import StremioKit
import SwiftUI

/// Rangée catalogue — `Equatable` + `.equatable()` pour skipper le body si seule une autre rangée change.
struct ItemRow: View, Equatable {
    let row: HomeRow

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row
    }

    /// Index O(1) hors cellules — évite `ForEach(Array(enumerated()))`.
    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: row.items.count)
        for (index, item) in row.items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        let indexById = itemIndexById
        return VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(row.title)
                .font(Theme.font(Theme.xl, .semibold))
                .pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(row.items) { item in
                        // Preview 16:9 élargit le slot du rail (décale les voisines). Pas en grille.
                        // Pas de railAppear ici : concurrence focus / scroll Home avec beaucoup d’addons.
                        PosterLink(item: item, wide: row.wide, previews: !row.wide)
                            .onAppear {
                                PosterPrefetch.near(
                                    items: row.items,
                                    around: indexById[item.id] ?? 0,
                                    wide: row.wide
                                )
                            }
                    }
                    if let catalog = row.catalog {
                        SeeAllCatalogCard(catalog: catalog, wide: row.wide)
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
        }
        .focusSection()
    }
}
