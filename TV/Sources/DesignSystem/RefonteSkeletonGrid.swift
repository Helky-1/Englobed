import SwiftUI

enum RefonteGridLayout {
    static func columns(
        count: Int,
        spacing: CGFloat = EnglobedDesign.columnSpacing
    ) -> [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: spacing),
            count: max(1, count)
        )
    }

    static func columnCount(width: CGFloat) -> Int {
        switch width {
        case EnglobedDesign.gridWidth6: return 6
        case EnglobedDesign.gridWidth5: return 5
        case EnglobedDesign.gridWidth4: return 4
        case EnglobedDesign.gridWidth3: return 3
        default: return max(1, Int((1_760 + EnglobedDesign.columnSpacing) / (width + EnglobedDesign.columnSpacing)))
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
            spacing: EnglobedDesign.rowSpacing
        ) {
            ForEach(0..<count, id: \.self) { _ in
                EnglobedSkeletonView(
                    style: skeletonStyle,
                    width: cardWidth ?? width
                )
            }
        }
        .padding(.vertical, EnglobedDesign.space24)
    }

    private var gridColumns: [GridItem] {
        if let cardWidth {
            return [GridItem(
                .adaptive(minimum: cardWidth, maximum: cardWidth),
                spacing: EnglobedDesign.columnSpacing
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
        .background(EnglobedDesign.background)
}

#Preview("Cartes vidéo") {
    RefonteSkeletonGrid(count: 4, shape: .video169, width: EnglobedDesign.gridWidth4)
        .background(EnglobedDesign.background)
}
#endif
