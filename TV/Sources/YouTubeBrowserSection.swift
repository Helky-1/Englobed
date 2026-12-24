import Foundation

enum YouTubeBrowserSection: String, CaseIterable, Identifiable, Hashable {
    case home
    case explore
    case search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return L("Home")
        case .explore: return L("Explore")
        case .search: return L("Search")
        }
    }
}
