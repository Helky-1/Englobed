import Foundation

public enum YouTubeExploreCategory: String, CaseIterable, Equatable, Sendable, Identifiable {
    case popular
    case music
    case gaming
    case news
    case live
    case sports
    case shorts

    public var id: String { rawValue }

    public var query: String {
        switch self {
        case .popular: return "popular"
        case .music: return "music"
        case .gaming: return "gaming"
        case .news: return "news today"
        case .live: return "live stream"
        case .sports: return "sports"
        case .shorts: return "#shorts"
        }
    }
}
