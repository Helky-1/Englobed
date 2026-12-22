import Foundation

public struct YouTubeDiscoveryCollection: Equatable, Sendable {
    public let id: String
    public let browseID: String
    public let title: String
    public let subtitle: String?
    public let thumbnailURL: String?

    public init(
        id: String,
        browseID: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: String? = nil
    ) {
        self.id = id
        self.browseID = browseID
        self.title = title
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
    }
}
