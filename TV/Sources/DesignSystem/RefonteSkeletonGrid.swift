import SwiftUI

enum RefonteGridLayout {
    static func columns(
        count: Int,
        spacing: CGFloat = EnglobedTheme.Design.columnSpacing
    ) -> [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: spacing),
            count: max(1, count)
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
    var width: CGFloat? = nil
    /// Largeur fixe de carte (même gabarit que `PosterGrid.cardWidth`) : colonnes adaptatives.
    var cardWidth: CGFloat? = nil

    var body: some View {
        LazyVGrid(
            columns: gridColumns,
            alignment: .leading,
            spacing: EnglobedTheme.Design.rowSpacing
        ) {
            ForEach(0..<count, id: \.self) { _ in
                EnglobedSkeletonView(
                    style: skeletonStyle,
                    width: cardWidth,
                    columnCount: cardWidth == nil ? columnCount : nil
                )
            }
        }
        .padding(.vertical, EnglobedTheme.Design.space24)
    }

    private var gridColumns: [GridItem] {
        if let cardWidth {
            return [GridItem(
                .adaptive(minimum: cardWidth, maximum: cardWidth),
                spacing: EnglobedTheme.Design.columnSpacing
            )]
        }
        return RefonteGridLayout.columns(count: columnCount)
    }

    private var resolvedWidth: CGFloat {
        width ?? shape.defaultWidth
    }

    private var columnCount: Int {
        RefonteGridLayout.columnCount(width: resolvedWidth)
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
