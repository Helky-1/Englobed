import EnglobeDCore
import SwiftUI

struct SeeAllCatalogCard: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.openRoute) private var openRoute
    let catalog: StremioCatalogRef
    var wide = false
    var cardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2

    var body: some View {
        MediaCard(
            title: L("See all"),
            subtitle: catalog.title,
            systemImage: "arrow.right",
            shape: wide ? .video169 : .poster23,
            width: cardWidth ?? (wide
                ? EnglobedTheme.Design.gridWidth4
                : PosterLink.width(chrome.posterSize)),
            titleLineLimit: titleLineLimit,
            subtitleLineLimit: subtitleLineLimit,
            action: { openRoute(.catalog(catalog)) }
        )
    }
}
