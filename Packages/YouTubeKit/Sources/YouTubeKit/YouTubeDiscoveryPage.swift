import Foundation

public struct YouTubeDiscoveryPage: Equatable, Sendable {
    public let shelves: [YouTubeDiscoveryShelf]
    public let nextContinuation: String?
    public let source: YouTubeDiscoveryPageSource
    public let isPersonalizationLimited: Bool

    public init(
        shelves: [YouTubeDiscoveryShelf],
        nextContinuation: String? = nil,
        source: YouTubeDiscoveryPageSource,
        isPersonalizationLimited: Bool = false
    ) {
        self.shelves = shelves
        self.nextContinuation = nextContinuation
        self.source = source
        self.isPersonalizationLimited = isPersonalizationLimited
    }

    public var items: [YouTubeDiscoveryItem] {
        shelves.flatMap(\.items)
    }

    public var isEmpty: Bool {
        items.isEmpty
    }

    public func appending(_ newPage: YouTubeDiscoveryPage) -> YouTubeDiscoveryPage {
        guard !newPage.isEmpty else {
            return YouTubeDiscoveryPage(
                shelves: shelves,
                nextContinuation: newPage.nextContinuation,
                source: source,
                isPersonalizationLimited: isPersonalizationLimited
            )
        }
        guard !shelves.isEmpty else {
            return YouTubeDiscoveryPage(
                shelves: newPage.shelves,
                nextContinuation: newPage.nextContinuation,
                source: source,
                isPersonalizationLimited: isPersonalizationLimited
            )
        }
        var seen = Set(shelves.flatMap(\.items).map(\.id))
        let uniqueItems = newPage.items.filter { seen.insert($0.id).inserted }
        guard !uniqueItems.isEmpty, let last = shelves.last else {
            return YouTubeDiscoveryPage(
                shelves: shelves,
                nextContinuation: newPage.nextContinuation,
                source: source,
                isPersonalizationLimited: isPersonalizationLimited
            )
        }
        var mergedShelves = shelves
        mergedShelves[mergedShelves.count - 1] = YouTubeDiscoveryShelf(
            id: last.id,
            title: last.title,
            items: last.items + uniqueItems
        )
        return YouTubeDiscoveryPage(
            shelves: mergedShelves,
            nextContinuation: newPage.nextContinuation,
            source: source,
            isPersonalizationLimited: isPersonalizationLimited
        )
    }
}
