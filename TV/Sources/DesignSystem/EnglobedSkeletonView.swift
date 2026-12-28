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

    init(style: Style, width: CGFloat? = nil) {
        self.style = style
        self.width = width
    }

    var body: some View {
        Group {
            switch style {
            case .hero:
                block(EnglobedTheme.Design.panelRadius)
                    .frame(maxWidth: .infinity, minHeight: 820)
            case .videoCard:
                cardContent(height: resolvedWidth * 9 / 16)
            case .poster:
                cardContent(height: resolvedWidth * 3 / 2)
            case .square:
                cardContent(height: resolvedWidth)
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
                .frame(maxWidth: .infinity, minHeight: 94)
            }
        }
        .accessibilityHidden(true)
    }

    private var resolvedWidth: CGFloat {
        width ?? (style == .videoCard ? EnglobedTheme.Design.gridWidth4 : EnglobedTheme.Design.gridWidth6)
    }

    private func cardContent(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            block(EnglobedTheme.Design.thumbnailRadius)
                .frame(width: resolvedWidth, height: height)
            textLines(width: resolvedWidth)
        }
    }

    private func block(_ radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
    }

    private func textLines(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            block(8).frame(maxWidth: .infinity).frame(height: 29)
            block(8).frame(width: width * 0.65, height: 25)
        }
        .frame(width: width)
        .frame(minHeight: 74, alignment: .topLeading)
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
