import IPTVKit
import UIKit

/// Snapshot passé depuis le representable (closures exclues de l’égalité SwiftUI).
struct GuideUIKitChannelListModel {
    var channelIds: [String]
    var indexById: [String: Int]
    var window: (start: Date, end: Date)
    var prefetchBusy: Bool
    var playId: (String) -> Void
    var onOpenProgram: (GuideProgramSelection) -> Void
    var onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)?
    var focusBridge: GuideFocusBridge?
    var rowHeight: CGFloat
    var labelWidth: CGFloat
    var hourWidth: CGFloat
    var totalWidth: CGFloat
    var contentInsets: NSDirectionalEdgeInsets
}
