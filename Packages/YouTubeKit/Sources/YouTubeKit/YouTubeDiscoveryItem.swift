import Foundation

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
