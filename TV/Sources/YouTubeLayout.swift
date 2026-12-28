import SwiftUI

enum YouTubeLayout {
    static let pageBottom: CGFloat = 96
    static let sectionSpacing = MediaTheme.sectionSpacing
    static let railSpacing = MediaTheme.railSpacing
    static let cardSpacing = MediaTheme.cardSpacing
    static let gridSpacing = MediaTheme.cardSpacing
}

extension View {
    func youTubePagePadding() -> some View {
        pagePadding()
            .padding(.bottom, YouTubeLayout.pageBottom)
    }
}
