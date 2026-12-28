import SwiftUI

enum RefonteGridLayout {
    static func columns(width: CGFloat, fitting: Bool) -> [GridItem] {
        if fitting {
            return [GridItem(.adaptive(minimum: width, maximum: width), spacing: EnglobedTheme.Design.columnSpacing)]
        }
        return Array(
            repeating: GridItem(.fixed(width), spacing: EnglobedTheme.Design.columnSpacing),
            count: columnCount(width: width)
        )
    }

    static func columnCount(width: CGFloat) -> Int {
        switch width {
        case EnglobedTheme.Design.gridWidth6: return 6
        case EnglobedTheme.Design.gridWidth5: return 5
        case EnglobedTheme.Design.gridWidth4: return 4
        case EnglobedTheme.Design.gridWidth3: return 3
        default: return max(1, Int((1_760 + EnglobedTheme.Design.columnSpacing) / (width + EnglobedTheme.Design.columnSpacing)))
        }
    }
}

struct RefonteSkeletonGrid: View {
    var count = 12
    var shape: MediaCard.Shape = .poster23
    var width: CGFloat = EnglobedTheme.Design.gridWidth6
    var fitting = false

    var body: some View {
        LazyVGrid(
            columns: RefonteGridLayout.columns(width: width, fitting: fitting),
            alignment: .leading,
            spacing: EnglobedTheme.Design.rowSpacing
        ) {
            ForEach(0..<count, id: \.self) { _ in
                EnglobedSkeletonView(style: skeletonStyle, width: width)
            }
        }
        .padding(.vertical, EnglobedTheme.Design.space24)
    }

    private var skeletonStyle: EnglobedSkeletonView.Style {
        switch shape {
        case .video169: return .videoCard
        case .poster23: return .poster
        case .square11, .artistCircle: return .square
        }
    }
}

#if DEBUG
#Preview("Affiches") {
    RefonteSkeletonGrid()
        .background(EnglobedTheme.Design.background)
}

#Preview("Cartes vidéo") {
    RefonteSkeletonGrid(count: 4, shape: .video169, width: EnglobedTheme.Design.gridWidth4)
        .background(EnglobedTheme.Design.background)
}
#endif
