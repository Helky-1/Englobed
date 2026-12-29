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

    init(
        style: Style,
        width: CGFloat? = nil
    ) {
        self.style = style
        self.width = width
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
                    .frame(height: 620)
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
            content.frame(width: resolvedWidth, alignment: .leading)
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

    private var resolvedWidth: CGFloat {
        width ?? (style == .videoCard
            ? EnglobedTheme.Design.gridWidth4
            : EnglobedTheme.Design.gridWidth6)
    }

    private func cardContent(aspectRatio: CGFloat) -> some View {
        let height = (resolvedWidth / aspectRatio).rounded()
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            block(EnglobedTheme.Design.thumbnailRadius)
                .frame(width: resolvedWidth, height: height)
            textLines
        }
        .frame(width: resolvedWidth, alignment: .leading)
    }

    private func block(_ radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
    }

    private var textLines: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            block(8).frame(maxWidth: .infinity).frame(height: 29)
            block(8)
                .frame(width: resolvedWidth * 0.65, height: 25)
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
