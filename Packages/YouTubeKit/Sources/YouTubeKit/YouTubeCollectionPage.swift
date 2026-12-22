import Foundation

public struct YouTubeCollectionPage: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let thumbnailURL: String?
    public let items: [YouTubeDiscoveryItem]
    public let nextContinuation: String?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: String? = nil,
        items: [YouTubeDiscoveryItem],
        nextContinuation: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
        self.items = items
        self.nextContinuation = nextContinuation
    }

    public var videos: [YouTubeUpNextItem] {
        items.compactMap { item in
            guard case .video(let video) = item else { return nil }
            return video
        }
    }

    public func appending(_ newPage: YouTubeCollectionPage) -> YouTubeCollectionPage {
        var seen = Set(items.map(\.id))
        let uniqueItems = newPage.items.filter { seen.insert($0.id).inserted }
        return YouTubeCollectionPage(
            id: id,
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnailURL,
            items: items + uniqueItems,
            nextContinuation: newPage.nextContinuation
        )
    }
}
