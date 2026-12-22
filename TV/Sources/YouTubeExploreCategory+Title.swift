import YouTubeKit

extension YouTubeExploreCategory {
    var title: String {
        switch self {
        case .popular: return L("Popular")
        case .music: return L("Music")
        case .gaming: return L("Gaming")
        case .news: return L("News")
        case .live: return L("Live")
        case .sports: return L("Sports")
        case .shorts: return L("Shorts")
        }
    }
}
