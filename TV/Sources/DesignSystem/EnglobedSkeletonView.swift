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

    var body: some View {
        switch style {
        case .hero:
            block(EnglobedTheme.Design.panelRadius)
                .frame(maxWidth: .infinity, minHeight: 820)
        case .videoCard:
            VStack(alignment: .leading, spacing: 22) {
                block(EnglobedTheme.Design.thumbnailRadius)
                    .frame(width: 410, height: 231)
                textLines(width: 410)
            }
        case .poster:
            VStack(alignment: .leading, spacing: 22) {
                block(EnglobedTheme.Design.thumbnailRadius)
                    .frame(width: 260, height: 390)
                textLines(width: 260)
            }
        case .square:
            VStack(alignment: .leading, spacing: 22) {
                block(EnglobedTheme.Design.thumbnailRadius)
                    .frame(width: 260, height: 260)
                textLines(width: 260)
            }
        case .row:
            HStack(spacing: EnglobedTheme.Design.space16) {
                block(EnglobedTheme.Design.thumbnailRadius)
                    .frame(width: 240, height: 135)
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    block(8).frame(maxWidth: .infinity).frame(height: 29)
                    block(8).frame(maxWidth: .infinity).frame(height: 25)
                }
                block(8).frame(width: 64, height: 25)
            }
            .padding(EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity, minHeight: 159)
        }
        .accessibilityHidden(true)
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
    }
}

#if DEBUG
#Preview("Hero") { EnglobedSkeletonView(style: .hero).background(EnglobedTheme.Design.background) }
#Preview("Vidéo") { EnglobedSkeletonView(style: .videoCard).padding().background(EnglobedTheme.Design.background) }
#Preview("Affiche") { EnglobedSkeletonView(style: .poster).padding().background(EnglobedTheme.Design.background) }
#Preview("Carré") { EnglobedSkeletonView(style: .square).padding().background(EnglobedTheme.Design.background) }
#Preview("Ligne") { EnglobedSkeletonView(style: .row).padding().background(EnglobedTheme.Design.background) }
#endif
