import IPTVKit
import UIKit

/// Snapshot passé depuis le representable (closures exclues de l’égalité SwiftUI).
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
