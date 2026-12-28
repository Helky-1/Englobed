import EnglobeDCore
import StremioKit
import SwiftUI

struct ItemRow: View, Equatable {
    let row: HomeRow

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row
    }

    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: row.items.count)
        for (index, item) in row.items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        let indexById = itemIndexById
        Shelf(
            title: row.title,
            isEmpty: row.items.isEmpty && row.catalog == nil,
            emptyMessage: L("Nothing here yet.")
        ) {
            ForEach(row.items) { item in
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
        .focusSection()
    }
}
