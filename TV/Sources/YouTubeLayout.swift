import SwiftUI

enum YouTubeLayout {
    static var pageTop: CGFloat { Theme.pageTopInset }
    static let pageBottom = Theme.px(64)
    static let sectionSpacing = Theme.px(24)
    static let railSpacing = Theme.px(32)
    static let cardSpacing = Theme.px(16)
    static let gridSpacing = Theme.px(20)
}

extension View {
    func youTubePagePadding() -> some View {
        pagePadding()
            .padding(.top, YouTubeLayout.pageTop)
            .padding(.bottom, YouTubeLayout.pageBottom)
    }
}
