import SwiftUI

struct EnglobedSkeletonView: View {
    enum Style {
        case hero
        case videoCard
        case poster
        case square
        case row
    }

    let style: Style
    let width: CGFloat?
    let columnCount: Int?
    let columnSpacing: CGFloat

    init(
        style: Style,
        width: CGFloat? = nil,
        columnCount: Int? = nil,
        columnSpacing: CGFloat = EnglobedTheme.Design.columnSpacing
    ) {
        self.style = style
        self.width = width
        self.columnCount = columnCount
        self.columnSpacing = columnSpacing
    }

    var body: some View {
        sizedContent
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var sizedContent: some View {
        let content = Group {
            switch style {
            case .hero:
                block(EnglobedTheme.Design.panelRadius)
                    .frame(maxWidth: .infinity)
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.57 }
            case .videoCard:
                cardContent(aspectRatio: 16 / 9)
            case .poster:
                cardContent(aspectRatio: 2 / 3)
            case .square:
                cardContent(aspectRatio: 1)
            case .row:
                HStack(spacing: EnglobedTheme.Design.space16) {
                    block(EnglobedTheme.Design.thumbnailRadius)
                        .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        block(8).frame(maxWidth: .infinity).frame(height: 29)
                        block(8).frame(maxWidth: .infinity).frame(height: 25)
                    }
                    Spacer(minLength: EnglobedTheme.Design.space16)
                    block(EnglobedTheme.Design.thumbnailRadius)
                        .frame(width: 32, height: 32)
                }
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.vertical, EnglobedTheme.Design.space16)
                .frame(maxWidth: .infinity)
            }
        }

        if isCard {
            if let width {
                content.frame(width: width, alignment: .leading)
            } else {
                content.containerRelativeFrame(
                    .horizontal,
                    count: columnCount ?? defaultColumnCount,
                    spacing: columnSpacing
                ) { width, _ in
                    width
                }
            }
        } else {
            content
        }
    }

    private var isCard: Bool {
        switch style {
        case .videoCard, .poster, .square: return true
        case .hero, .row: return false
        }
    }

    private var defaultColumnCount: Int {
        style == .videoCard ? 4 : 6
    }

    private func cardContent(aspectRatio: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            block(EnglobedTheme.Design.thumbnailRadius)
                .frame(maxWidth: .infinity)
                .aspectRatio(aspectRatio, contentMode: .fit)
            textLines
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func block(_ radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
    }

    private var textLines: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            block(8).frame(maxWidth: .infinity).frame(height: 29)
            block(8)
                .containerRelativeFrame(.horizontal) { width, _ in width * 0.65 }
                .frame(height: 25)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Hero") { EnglobedSkeletonView(style: .hero).background(EnglobedTheme.Design.background) }
#Preview("Vidéo") { EnglobedSkeletonView(style: .videoCard).padding().background(EnglobedTheme.Design.background) }
#Preview("Affiche") { EnglobedSkeletonView(style: .poster).padding().background(EnglobedTheme.Design.background) }
#Preview("Grande affiche") { EnglobedSkeletonView(style: .poster, width: 410).padding().background(EnglobedTheme.Design.background) }
#Preview("Carré") { EnglobedSkeletonView(style: .square).padding().background(EnglobedTheme.Design.background) }
#Preview("Ligne") { EnglobedSkeletonView(style: .row).padding().background(EnglobedTheme.Design.background) }
#endif
