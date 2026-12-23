import Foundation

public enum YouTubeSearchFilter: String, CaseIterable, Equatable, Hashable, Sendable {
    case all
    case videos
    case channels
    case playlists

    public var params: String? {
        switch self {
        case .all: return nil
        case .videos: return "EgIQAQ=="
        case .channels: return "EgIQAg=="
        case .playlists: return "EgIQAw=="
        }
    }
}
