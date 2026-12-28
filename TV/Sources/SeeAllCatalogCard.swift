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
            width: wide ? EnglobedTheme.Design.gridWidth4 : PosterLink.width(chrome.posterSize),
            action: { openRoute(.catalog(catalog)) }
        )
    }
}
