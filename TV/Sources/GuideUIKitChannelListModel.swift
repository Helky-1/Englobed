import IPTVKit
import UIKit

/// Contrat pont SwiftUI → UIKit guide (catalogues massifs).
///
/// - `loadPage` renvoie des **ids namespacés** (`providerId:local`), jamais les ids SQLite bruts.
/// - `totalCount` / `onViewport` utilisent des indices **absolus** dans la catégorie.
/// - `preferredChannelId` doit exister dans la catégorie courante pour le focus initial.
/// - Pas de rewrite SwiftUI du guide : UICollectionView reste volontaire pour la perf.
struct GuideUIKitChannelListModel {
    var totalCount: Int
    var categoryId: String?
    var preferredChannelId: String?
    var window: (start: Date, end: Date)
    var prefetchBusy: Bool
    var playId: (String) -> Void
    var onOpenProgram: (GuideProgramSelection) -> Void
    var onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)?
    var focusBridge: GuideFocusBridge?
    var loadPage: (_ offset: Int, _ limit: Int) async -> [String]
    var rowHeight: CGFloat
    var labelWidth: CGFloat
    var hourWidth: CGFloat
    var totalWidth: CGFloat
    var contentInsets: NSDirectionalEdgeInsets
}
