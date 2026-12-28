import SwiftUI

enum YouTubeLayout {
    static let pageBottom: CGFloat = 96
    static let sectionSpacing = EnglobedTheme.Design.sectionSpacing
    static let railSpacing = EnglobedTheme.Design.railSpacing
    static let cardSpacing = EnglobedTheme.Design.space24
    static let gridSpacing = EnglobedTheme.Design.space24

    static func sectionSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedTheme.Design.rowSpacing : sectionSpacing
    }

    static func railSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedTheme.Design.rowSpacing : railSpacing
    }

    static func cardSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedTheme.Design.columnSpacing : cardSpacing
    }

    static func gridSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedTheme.Design.rowSpacing : gridSpacing
    }
}

extension View {
    func youTubePagePadding() -> some View {
        youTubePagePadding(for: .legacy)
    }

    func youTubePagePadding(for presentation: YouTubePresentationMode) -> some View {
        pagePadding()
            .padding(
                .bottom,
                presentation == .roadmap ? EnglobedTheme.Design.space24 : YouTubeLayout.pageBottom
            )
    }
}
