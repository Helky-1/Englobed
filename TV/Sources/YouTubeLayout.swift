import SwiftUI

enum YouTubeLayout {
    static let pageBottom: CGFloat = 96
    static let sectionSpacing = EnglobedDesign.sectionSpacing
    static let railSpacing = EnglobedDesign.railSpacing
    static let cardSpacing = EnglobedDesign.space24
    static let gridSpacing = EnglobedDesign.space24

    static func sectionSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedDesign.space40 : sectionSpacing
    }

    static func railSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedDesign.space40 : railSpacing
    }

    static func cardSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedDesign.columnSpacing : cardSpacing
    }

    static func gridSpacing(for presentation: YouTubePresentationMode) -> CGFloat {
        presentation == .roadmap ? EnglobedDesign.rowSpacing : gridSpacing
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
                presentation == .roadmap ? EnglobedDesign.space24 : YouTubeLayout.pageBottom
            )
    }
}
