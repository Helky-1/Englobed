import EnglobeDCore
import SwiftUI

struct SeeAllCatalogCard: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.openRoute) private var openRoute
    let catalog: StremioCatalogRef
    var wide = false

    var body: some View {
        MediaCard(
            title: L("See all"),
            subtitle: catalog.title,
            systemImage: "arrow.right",
            shape: wide ? .video169 : .poster23,
            columnCount: wide ? 4 : PosterLink.columnCount(chrome.posterSize),
            action: { openRoute(.catalog(catalog)) }
        )
    }
}
