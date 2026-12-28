import EnglobeDCore
import StremioKit
import SwiftUI

struct PosterGrid: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.isShellPlaceActive) private var placeActive
    let items: [Item]
    var fitting = false
    var wide = false
    var onLast: (() -> Void)? = nil

    private var width: CGFloat {
        wide ? EnglobedTheme.Design.gridWidth4 : PosterLink.width(chrome.posterSize)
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
            columns: RefonteGridLayout.columns(width: width, fitting: fitting),
            alignment: .leading,
            spacing: EnglobedTheme.Design.rowSpacing
        ) {
            ForEach(items) { item in
                PosterLink(item: item, wide: wide, previews: !wide)
                    .onAppear {
                        PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: wide)
                        if item.id == lastId { onLast?() }
                    }
            }
        }
        .padding(.vertical, EnglobedTheme.Design.space24)
        .onChange(of: placeActive) { _, active in
            if !active { PosterPrefetch.cancel() }
        }
        .onDisappear { PosterPrefetch.cancel() }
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
