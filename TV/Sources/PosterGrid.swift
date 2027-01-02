import EnglobeDCore
import StremioKit
import SwiftUI

struct PosterGrid: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.isShellPlaceActive) private var placeActive
    let items: [Item]
    var wide = false
    /// Largeur fixe de carte (gabarit des rangées de l'Accueil) : colonnes adaptatives.
    var cardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2
    /// Mémoire de focus (retour de fiche sur la même carte) ; nil = comportement inchangé.
    var focusRowId: String? = nil
    var onLast: (() -> Void)? = nil
    @Namespace private var gridScope
    @State private var restoredId: String?
    @State private var lastFocusedIndex = 0

    private var columnCount: Int {
        wide ? 4 : PosterLink.columnCount(chrome.posterSize)
    }

    private var gridColumns: [GridItem] {
        if let cardWidth, !wide {
            return [GridItem(
                .adaptive(minimum: cardWidth, maximum: cardWidth),
                spacing: EnglobedDesign.columnSpacing
            )]
        }
        return RefonteGridLayout.columns(count: columnCount)
    }

    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: items.count)
        for (index, item) in items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        if focusRowId != nil {
            gridContent
                .focusScope(gridScope)
                .onAppear { hydrateRailFocus() }
                .onChange(of: items.map(\.id)) { _, _ in hydrateRailFocus() }
        } else {
            gridContent
        }
    }

    private var gridContent: some View {
        let indexById = itemIndexById
        let lastId = items.last?.id
        return LazyVGrid(
            columns: gridColumns,
            alignment: .leading,
            spacing: EnglobedDesign.rowSpacing
        ) {
            ForEach(items) { item in
                PosterLink(
                    item: item,
                    wide: wide,
                    previews: false,
                    cardWidth: wide ? nil : cardWidth,
                    titleLineLimit: titleLineLimit,
                    subtitleLineLimit: subtitleLineLimit,
                    onFocused: {
                        guard let focusRowId else { return }
                        RailFocusMemory.note(rowId: focusRowId, itemId: item.id)
                        if let index = items.firstIndex(where: { $0.id == item.id }) {
                            lastFocusedIndex = index
                        }
                    }
                )
                    .prefersDefaultFocus(focusRowId != nil && item.id == restoredId, in: gridScope)
                    .onAppear {
                        PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: wide)
                        if item.id == lastId { onLast?() }
                    }
            }
        }
        .padding(.vertical, EnglobedDesign.space24)
        .onChange(of: placeActive) { _, active in
            if !active { PosterPrefetch.cancel() }
        }
        .onDisappear { PosterPrefetch.cancel() }
    }

    private func hydrateRailFocus() {
        // Écrit les notes en attente avant de relire le focus mémorisé.
        RailFocusMemory.flush()
        guard let focusRowId else {
            restoredId = items.first?.id
            return
        }
        let map = Preferences.stringDictionary(.shellRailFocus)
        let remembered = ShellStateRestore.railFocus(in: map, rowId: focusRowId)
        if let remembered, let index = items.firstIndex(where: { $0.id == remembered }) {
            restoredId = items[index].id
            lastFocusedIndex = index
        } else if !items.isEmpty {
            // La carte d'origine a disparu : focus sur sa voisine à la même position,
            // jamais en haut sans raison.
            restoredId = items[min(lastFocusedIndex, items.count - 1)].id
        } else {
            restoredId = nil
        }
    }
}

enum PosterPrefetch {
    private static var task: Task<Void, Never>?

    static func near(items: [Item], around index: Int, wide: Bool, window: Int = 4) {
        guard !items.isEmpty, index >= 0, index < items.count else { return }
        let lo = max(0, index - 1)
        let hi = min(items.count, index + window + 1)
        let height = wide ? 360 : 504
        let urls = items[lo..<hi].compactMap { item -> URL? in
            if wide {
                return ArtURL.still(item, height: height) ?? ArtURL.backdrop(item, height: height)
            }
            return ArtURL.poster(item, height: height)
        }
        task?.cancel()
        task = Task {
            await ImageMemoryCache.prefetch(urls, maxConcurrent: 4)
        }
    }

    static func cancel() {
        task?.cancel()
        task = nil
    }
}
