import EnglobeDCore
import StremioKit
import SwiftUI

/// Grille paginée d’un catalogue Stremio (`skip`).
struct CatalogBrowseView: View {
    @Environment(Session.self) private var session
    let catalog: StremioCatalogRef
    @State private var items: [Item] = []
    @State private var loading = false
    @State private var started = false
    @State private var exhausted = false
    @State private var pageTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            PageTitle(text: catalog.title)
            PosterGrid(items: items, wide: catalog.usesWidePosters) {
                pageTask?.cancel()
                pageTask = Task { await more() }
            }
            if loading { ProgressView().padding() }
            if !loading && started && items.isEmpty {
                ContentUnavailableView {
                    Label(L("Library"), systemImage: "square.stack")
                } description: {
                    Text(L("Nothing in this library."))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, pageMargin)
            }
        }
        .edgeToEdge()
        .task {
            guard !started else { return }
            started = true
            await more()
        }
        .onDisappear {
            pageTask?.cancel()
            pageTask = nil
        }
    }

    private func more() async {
        guard !loading, !exhausted else { return }
        loading = true
        defer { loading = false }
        let page = await session.services.catalogs.catalogPage(
            baseURL: catalog.baseURL,
            type: catalog.catalogType,
            catalogID: catalog.catalogID,
            skip: items.count
        )
        guard !Task.isCancelled else { return }
        if page.isEmpty {
            exhausted = true
            return
        }
        let mapped = StremioLibraryBridge.decorate(
            page.map { $0.asItem() },
            using: session.services.library
        )
        guard !Task.isCancelled else { return }
        items.append(contentsOf: mapped.filter { new in !items.contains { $0.id == new.id } })
        if page.count < 20 { exhausted = true }
    }
}
