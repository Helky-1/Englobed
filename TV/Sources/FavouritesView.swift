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
    @State private var loadFailed = false

    private var sortIdentity: String { "\(sort.rawValue)|\(descending)" }

    var body: some View {
        ScrollView {
            SortFilterBar(filter: .constant(nil), sorts: [.added, .name, .released, .rating], sort: $sort, descending: $descending)
            if loadFailed && items.isEmpty {
                EnglobedMessageStateView(
                    kind: .error,
                    message: L("Something went wrong."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await load() } }
                )
            } else if !loaded && items.isEmpty {
                RefonteSkeletonGrid()
            } else if loaded && items.isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: L("Titles you favourite show here."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await load() } }
                )
            } else {
                PosterGrid(items: items, focusRowId: "you.favourites")
            }
        }
        .edgeToEdge()
        .task(id: sortIdentity) { await load() }
        .refreshOnReturn { await load() }
        .reloadOnWatchChange { await load() }
    }

    private func load() async {
        var failed = false
        do {
            _ = try await session.services.library.pull(force: false)
        } catch {
            failed = true
        }
        guard !Task.isCancelled else { return }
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
        // Erreur affichée seulement si rien à montrer (le cache disque reste lisible hors ligne).
        loadFailed = failed && listed.isEmpty
        loaded = true
    }
}
