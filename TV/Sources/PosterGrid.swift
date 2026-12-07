import EnglobeDCore
import StremioKit
import SwiftUI

/// Posters in rows of six, which a page of items shows.
struct PosterGrid: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.isShellPlaceActive) private var placeActive
    let items: [Item]
    /// As many columns as fit, rather than six, for a page that may be narrower than the screen.
    var fitting = false
    /// Catalogues `tv` : grille de cartes paysage (même rail que la Home).
    var wide = false
    /// En dernier pour le trailing closure (`PosterGrid(items:…, wide:…) { … }`).
    var onLast: (() -> Void)? = nil

    private var columns: [GridItem] {
        let size = wide ? WideCard.size.width : PosterLink.width(chrome.posterSize)
        if fitting { return [GridItem(.adaptive(minimum: size, maximum: size), spacing: Theme.px(16))] }
        // Six across at the usual size; as many as the page held at it otherwise.
        let count = Int((Theme.px(168) * 6 + Theme.px(16) * 5 + Theme.px(16)) / (size + Theme.px(16)))
        return Array(repeating: GridItem(.fixed(size), spacing: Theme.px(16)), count: max(count, 1))
    }

    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: items.count)
        for (index, item) in items.enumerated() {
            map[item.id] = index
        }
        return map
    }

    var body: some View {
        let indexById = itemIndexById
        let lastId = items.last?.id
        return LazyVGrid(
            columns: columns,
            alignment: .leading,
            spacing: Theme.px(28)
        ) {
            ForEach(items) { item in
                PosterLink(item: item, wide: wide, previews: !wide)
                    .onAppear {
                        PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: wide)
                        if item.id == lastId { onLast?() }
                    }
            }
        }
        .pagePadding()
        .padding(.vertical, Theme.px(16))
        .onChange(of: placeActive) { _, active in
            if !active { PosterPrefetch.cancel() }
        }
        .onDisappear { PosterPrefetch.cancel() }
    }
}

/// Prefetch posters voisins (viewport) — même idée que logos IPTV.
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
