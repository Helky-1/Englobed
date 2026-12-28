import EnglobeDCore
import StremioKit
import SwiftUI

struct CatalogBrowseView: View {
    @Environment(Session.self) private var session
    @Environment(\.cardChrome) private var chrome
    let catalog: StremioCatalogRef
    @State private var items: [Item] = []
    @State private var loading = false
    @State private var started = false
    @State private var exhausted = false
    @State private var pageTask: Task<Void, Never>?

    private var shape: MediaCard.Shape {
        catalog.usesWidePosters ? .video169 : .poster23
    }

    private var width: CGFloat {
        catalog.usesWidePosters ? EnglobedTheme.Design.gridWidth4 : PosterLink.width(chrome.posterSize)
    }

    var body: some View {
        ScrollView {
            RefontePageTitle(text: catalog.title)
            if items.isEmpty && (!started || loading) {
                RefonteSkeletonGrid(shape: shape, width: width)
            } else {
                PosterGrid(items: items, wide: catalog.usesWidePosters) {
                    pageTask?.cancel()
                    pageTask = Task { await more() }
                }
            }
            if loading && !items.isEmpty {
                RefonteSkeletonGrid(count: 4, shape: shape, width: width)
            }
            if !loading && started && items.isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: L("Nothing in this library."),
                    actionTitle: L("Try again"),
                    onAction: {
                        Task {
                            exhausted = false
                            await more()
                        }
                    }
                )
            }
        }
        .edgeToEdge()
        .task(id: catalog.id) {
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
