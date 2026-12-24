import Foundation
import YouTubeKit

enum YouTubeTab: String, CaseIterable, Identifiable, Hashable {
    case home
    case trends
    case music
    case gaming
    case info
    case search
    case library

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return L("Home")
        case .trends: return L("Trending")
        case .music: return L("Music")
        case .gaming: return L("Gaming")
        case .info: return L("Information")
        case .search: return L("Search")
        case .library: return L("Library")
        }
    }

    var exploreCategory: YouTubeExploreCategory? {
        switch self {
        case .trends: return .popular
        case .music: return .music
        case .gaming: return .gaming
        case .info: return .news
        case .home, .search, .library: return nil
        }
    }
}
