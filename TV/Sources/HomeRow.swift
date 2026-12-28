import EnglobeDCore
import SwiftUI

struct HomeRow: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [Item]
    var catalog: StremioCatalogRef?
    /// Stills rather than posters: what's under way.
    var wide = false
}

enum HomeCompactLayout {
    static let wideCardWidth: CGFloat = 320
    static let rowSpacing: CGFloat = 40
    static let titleSpacing: CGFloat = 8
    static let verticalPadding: CGFloat = 16
    static let titleLineLimit = 1
    static let subtitleLineLimit = 1

    static func posterWidth(for size: String) -> CGFloat {
        switch size {
        case "large": return 320
        case "medium": return 260
        default: return 220
        }
    }
}
