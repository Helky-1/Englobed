import EnglobeDCore
import StremioKit
import SwiftUI

/// Contenu « Favoris » de l'onglet Vous — sans ScrollView vertical :
/// celui de YouView défile titre, pilules et contenu ensemble.
struct FavouritesView: View {
    @Environment(Session.self) private var session
    @Bindable var model: YouFavoritesModel

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            SortFilterBar(filter: .constant(nil), sorts: [.added, .name, .released, .rating], sort: $model.sort, descending: $model.descending)
            if model.loadFailed && model.items.isEmpty {
                EnglobedMessageStateView(
                    kind: .error,
                    message: L("Something went wrong."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await model.load(session: session) } }
                )
            } else if !model.loaded && model.items.isEmpty {
                RefonteSkeletonGrid()
            } else if model.loaded && model.items.isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: L("Titles you favourite show here."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await model.load(session: session) } }
                )
            } else {
                PosterGrid(items: model.items, focusRowId: "you.favourites")
            }
        }
        .task(id: model.sortIdentity) { await model.load(session: session) }
        .refreshOnReturn { await model.load(session: session) }
        .reloadOnWatchChange { await model.load(session: session) }
    }
}
