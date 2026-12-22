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

public enum YouTubeDiscoveryItem: Equatable, Sendable, Identifiable {
    case video(YouTubeUpNextItem)
    case channel(YouTubeDiscoveryCollection)
    case playlist(YouTubeDiscoveryCollection)

    public var id: String {
        switch self {
        case .video(let item): return "video:\(item.videoID.rawValue)"
        case .channel(let collection): return "channel:\(collection.id)"
        case .playlist(let collection): return "playlist:\(collection.id)"
        }
    }

    public var title: String {
        switch self {
        case .video(let item): return item.title
        case .channel(let collection), .playlist(let collection): return collection.title
        }
    }

    public var subtitle: String? {
        switch self {
        case .video(let item): return item.channelName
        case .channel(let collection), .playlist(let collection): return collection.subtitle
        }
    }

    public var thumbnailURL: String? {
        switch self {
        case .video(let item): return item.thumbnailURL
        case .channel(let collection), .playlist(let collection): return collection.thumbnailURL
        }
    }

    public var video: YouTubeUpNextItem? {
        guard case .video(let item) = self else { return nil }
        return item
    }

    public var collection: YouTubeDiscoveryCollection? {
        switch self {
        case .video: return nil
        case .channel(let collection), .playlist(let collection): return collection
        }
    }
}

public struct YouTubeCollectionPage: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let thumbnailURL: String?
    public let items: [YouTubeDiscoveryItem]

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: String? = nil,
        items: [YouTubeDiscoveryItem]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
        self.items = items
    }

    public var videos: [YouTubeUpNextItem] {
        items.compactMap { item in
            guard case .video(let video) = item else { return nil }
            return video
        }
    }
}
