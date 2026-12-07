import EnglobeDCore
import StremioKit
import SwiftUI

struct FavouritesView: View {
    @Environment(Session.self) private var session
    /// The web app's favourites sorts, newest added first.
    @State private var sort: SortKey = .added
    @State private var descending = true
    @State private var items: [Item] = []
    @State private var loaded = false

    private var sortIdentity: String { "\(sort.rawValue)|\(descending)" }

    var body: some View {
        ScrollView {
            PageTitle(text: L("Favourites"))
            SortFilterBar(filter: .constant(nil), sorts: [.added, .name, .released, .rating], sort: $sort, descending: $descending)
            if loaded && items.isEmpty {
                ContentUnavailableView {
                    Label(L("Favourites"), systemImage: "heart")
                } description: {
                    Text(L("Titles you favourite show here."))
                }
                .frame(maxWidth: .infinity)
                .pagePadding()
                .padding(.vertical, pageMargin)
                .focusable()
            } else {
                PosterGrid(items: items)
            }
        }
        .edgeToEdge()
        .task(id: sortIdentity) { await load() }
        .refreshOnReturn { await load() }
        .reloadOnWatchChange { await load() }
    }

    private func load() async {
        _ = try? await session.services.library.pull(force: false)
        var listed = await StremioLibraryBridge.enrichBoard(
            session.services.library.libraryBoard(),
            session: session
        )
        switch sort {
        case .name:
            listed.sort {
                ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == (descending ? .orderedDescending : .orderedAscending)
            }
        case .added, .released, .rating, .runtime:
            if !descending { listed.reverse() }
        }
        guard !Task.isCancelled else { return }
        items = listed
        loaded = true
    }
}
