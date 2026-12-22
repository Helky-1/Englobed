import Foundation

public struct YouTubeDiscoveryShelf: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String?
    public let items: [YouTubeDiscoveryItem]

    public init(id: String, title: String? = nil, items: [YouTubeDiscoveryItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}
