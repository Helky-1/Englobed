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
