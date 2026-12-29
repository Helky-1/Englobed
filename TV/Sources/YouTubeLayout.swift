import SwiftUI

enum YouTubeLayout {
    static let sectionSpacing = EnglobedDesign.space40
    static let railSpacing = EnglobedDesign.space40
    static let cardSpacing = EnglobedDesign.columnSpacing
    static let gridSpacing = EnglobedDesign.rowSpacing
}

extension View {
    func youTubePagePadding() -> some View {
        pagePadding()
            .padding(.bottom, EnglobedDesign.space24)
    }
}
