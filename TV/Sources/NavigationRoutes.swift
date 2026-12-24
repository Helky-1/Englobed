import EnglobeDCore
import SwiftUI
import YouTubeMusicKit

/// Destination navigation : fiche titre ou grille catalogue Stremio.
enum Route: Hashable {
    case item(Item)
    case catalog(StremioCatalogRef)
    /// Collection YouTube Music (album, playlist, artiste, mix).
    case musicCollection(MusicCollectionRef)
    case musicQueue
}

/// After an episode ends, the series page focuses the next episode card once.
@MainActor
enum DetailArrival {
    static var focusNextEpisode = false
}

/// Référence catalogue addon pour « Voir tout » + pagination `skip`.
struct StremioCatalogRef: Hashable, Identifiable {
    var id: String
    var title: String
    var baseURL: String
    var catalogType: String
    var catalogID: String

    /// Catalogues Stremio `type: tv` (Live Now, etc.) : cartes paysage comme Stremio TV.
    var usesWidePosters: Bool {
        catalogType.caseInsensitiveCompare("tv") == .orderedSame
    }
}

/// Référence d'une collection YouTube Music pour `Route.musicCollection`.
struct MusicCollectionRef: Hashable, Identifiable {
    var browseID: String
    var title: String
    var params: String?
    var kind: MusicCollectionKind
    var subtitle: String?
    var thumbnailURL: String?

    var id: String { browseID }
    var collection: MusicCollection {
        MusicCollection(
            browseID: browseID,
            title: title,
            subtitle: subtitle,
            kind: kind,
            thumbnailURL: thumbnailURL,
            params: params
        )
    }

    init(
        browseID: String,
        title: String,
        params: String? = nil,
        kind: MusicCollectionKind = .unknown,
        subtitle: String? = nil,
        thumbnailURL: String? = nil
    ) {
        self.browseID = browseID
        self.title = title
        self.params = params
        self.kind = kind
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
    }

    init(from collection: MusicCollection) {
        self.browseID = collection.browseID
        self.title = collection.title
        self.params = collection.params
        self.kind = collection.kind
        self.subtitle = collection.subtitle
        self.thumbnailURL = collection.thumbnailURL
    }
}

extension View {
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .item(let item):
                DetailView(item: item)
                    .toolbar(.hidden, for: .navigationBar)
            case .catalog(let catalog):
                CatalogBrowseView(catalog: catalog)
                    .toolbar(.hidden, for: .navigationBar)
            case .musicCollection(let ref):
                MusicCollectionView(ref: ref)
                    .toolbar(.hidden, for: .navigationBar)
            case .musicQueue:
                MusicQueueView()
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
    }
}

/// Beside the docked rail a page starts flush against it, with 40 px on the far side.
let pageMargin = Theme.px(40)

/// Room beside the rail for a focused card's ring, drawn just outside the card.
let pageInset = Theme.px(8)

extension View {
    /// A page's edges: 8 px off the rail, which a focused card's ring needs, and 40 px on the far side.
    func pagePadding() -> some View { padding(.leading, pageInset).padding(.trailing, pageMargin) }

    /// The web app draws a TV's pages edge to edge. A scroll view otherwise insets its content
    /// by tvOS's TV-safe margins, even inside a screen that ignores them.
    func edgeToEdge() -> some View {
        scrollClipDisabled().ignoresSafeArea()
    }

    func mediaEdgeToEdge() -> some View {
        scrollClipDisabled().ignoresSafeArea(.container, edges: .horizontal)
    }
}
