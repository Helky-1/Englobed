import EnglobeDCore
import StremioKit
import SwiftUI

struct ItemRow: View, Equatable {
    let row: HomeRow
    var cardWidth: CGFloat? = nil
    var wideCardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2
    var titleSpacing: CGFloat = EnglobedDesign.space24
    var verticalPadding: CGFloat = EnglobedDesign.space24
    var cardSpacing: CGFloat = EnglobedDesign.columnSpacing

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row
            && lhs.cardWidth == rhs.cardWidth
            && lhs.wideCardWidth == rhs.wideCardWidth
            && lhs.titleLineLimit == rhs.titleLineLimit
            && lhs.subtitleLineLimit == rhs.subtitleLineLimit
            && lhs.titleSpacing == rhs.titleSpacing
            && lhs.verticalPadding == rhs.verticalPadding
            && lhs.cardSpacing == rhs.cardSpacing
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
            emptyMessage: L("Nothing here yet."),
            titleSpacing: titleSpacing,
            verticalPadding: verticalPadding,
            cardSpacing: cardSpacing
        ) {
            ForEach(row.items) { item in
                PosterLink(
                    item: item,
                    wide: row.wide,
                    previews: !row.wide,
                    cardWidth: cardWidth,
                    wideCardWidth: wideCardWidth,
                    titleLineLimit: titleLineLimit,
                    subtitleLineLimit: subtitleLineLimit
                )
                    .onAppear {
                        PosterPrefetch.near(
                            items: row.items,
                            around: indexById[item.id] ?? 0,
                            wide: row.wide
                        )
                    }
            }
            if let catalog = row.catalog {
                SeeAllCatalogCard(
                    catalog: catalog,
                    wide: row.wide,
                    cardWidth: row.wide ? (wideCardWidth ?? cardWidth) : cardWidth,
                    titleLineLimit: titleLineLimit,
                    subtitleLineLimit: subtitleLineLimit
                )
            }
        }
        .focusSection()
    }
}
