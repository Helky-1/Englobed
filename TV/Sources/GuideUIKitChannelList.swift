import IPTVKit
import SwiftUI
import UIKit

/// Liste guide native (`UICollectionView`) — virtualisation sur `totalCount` + cache de pages.
struct GuideUIKitChannelList: UIViewControllerRepresentable, Equatable {
    let totalCount: Int
    let categoryId: String?
    let preferredChannelId: String?
    let window: (start: Date, end: Date)
    let prefetchBusy: Bool
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)? = nil
    let focusBridge: GuideFocusBridge
    let loadPage: (_ offset: Int, _ limit: Int) async -> [String]
    /// Largeur réelle du panneau (via `onGeometryChange` parent).
    var containerWidth: CGFloat

    private let rowHeight = GuideUIKitTheme.rowHeight
    private let labelWidth = GuideUIKitTheme.labelWidth
    private let preferredHourWidth = GuideUIKitTheme.preferredHourWidth

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.totalCount == rhs.totalCount
            && lhs.categoryId == rhs.categoryId
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
            && lhs.prefetchBusy == rhs.prefetchBusy
            && abs(lhs.containerWidth - rhs.containerWidth) < 0.5
    }

    func makeUIViewController(context: Context) -> GuideUIKitChannelListController {
        let controller = GuideUIKitChannelListController()
        controller.apply(makeModel())
        return controller
    }

    func updateUIViewController(_ controller: GuideUIKitChannelListController, context: Context) {
        controller.apply(makeModel())
    }

    private func makeModel() -> GuideUIKitChannelListModel {
        let width = max(containerWidth, 1)
        let hour = hourWidth(for: width)
        let hours = CGFloat(max(window.end.timeIntervalSince(window.start) / 3600, 1))
        return GuideUIKitChannelListModel(
            totalCount: totalCount,
            categoryId: categoryId,
            preferredChannelId: preferredChannelId,
            window: window,
            prefetchBusy: prefetchBusy,
            playId: playId,
            onOpenProgram: onOpenProgram,
            onViewport: onViewport,
            onRetryGuide: onRetryGuide,
            focusBridge: focusBridge,
            loadPage: loadPage,
            rowHeight: rowHeight,
            labelWidth: labelWidth,
            hourWidth: hour,
            totalWidth: hour * hours,
            contentInsets: NSDirectionalEdgeInsets(
                top: 0,
                leading: 0,
                bottom: GuideUIKitTheme.contentBottom,
                trailing: 0
            )
        )
    }

    private func hourWidth(for containerWidth: CGFloat) -> CGFloat {
        let windowHours = CGFloat(max(window.end.timeIntervalSince(window.start) / 3600, 1))
        let gutter = GuideUIKitTheme.gutter
        let laneBudget = max(
            EnglobedTheme.Design.space64,
            containerWidth - labelWidth - gutter
        )
        if preferredHourWidth * windowHours <= laneBudget {
            return preferredHourWidth
        }
        return laneBudget / windowHours
    }
}
