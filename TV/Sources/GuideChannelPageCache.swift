import Foundation

/// Cache LRU de pages d’ids pour le guide UIKit (`totalCount` + virtualisation).
/// Pages de 64, au plus 3 pages en mémoire.
@MainActor
final class GuideChannelPageCache {
    static let pageSize = 64
    static let maxPages = 3

    private var pages: [Int: [String]] = [:]
    private var lru: [Int] = []
    var loadPage: (_ offset: Int, _ limit: Int) async -> [String] = { _, _ in [] }

    func invalidate() {
        pages.removeAll(keepingCapacity: true)
        lru.removeAll(keepingCapacity: true)
    }

    /// Id synchrone si la page est chaude ; sinon `nil`.
    func id(at absoluteIndex: Int) -> String? {
        guard absoluteIndex >= 0 else { return nil }
        let pageIndex = absoluteIndex / Self.pageSize
        let offset = absoluteIndex % Self.pageSize
        guard let page = pages[pageIndex], offset < page.count else { return nil }
        touch(pageIndex)
        return page[offset]
    }

    /// Charge la page contenant `absoluteIndex` si absente.
    func ensurePage(containing absoluteIndex: Int) async {
        guard absoluteIndex >= 0 else { return }
        let pageIndex = absoluteIndex / Self.pageSize
        if pages[pageIndex] != nil {
            touch(pageIndex)
            return
        }
        let offset = pageIndex * Self.pageSize
        let ids = await loadPage(offset, Self.pageSize)
        pages[pageIndex] = ids
        touch(pageIndex)
        evictIfNeeded()
    }

    /// Chauffe la page courante ±1.
    func prefetch(around absoluteIndex: Int) async {
        guard absoluteIndex >= 0 else { return }
        let pageIndex = absoluteIndex / Self.pageSize
        await ensurePage(containing: absoluteIndex)
        if pageIndex > 0 {
            await ensurePage(containing: (pageIndex - 1) * Self.pageSize)
        }
        await ensurePage(containing: (pageIndex + 1) * Self.pageSize)
    }

    private func touch(_ pageIndex: Int) {
        lru.removeAll { $0 == pageIndex }
        lru.append(pageIndex)
    }

    private func evictIfNeeded() {
        while pages.count > Self.maxPages, let oldest = lru.first {
            lru.removeFirst()
            pages.removeValue(forKey: oldest)
        }
    }
}
