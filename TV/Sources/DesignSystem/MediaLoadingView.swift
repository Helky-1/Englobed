import SwiftUI

struct MediaLoadingView: View {
    enum Kind {
        case hero
        case videoCard
        case videoRow
        case collectionCard
        case songRow
    }

    let kind: Kind

    var body: some View {
        switch kind {
        case .hero:
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous)
                .fill(EnglobedTheme.Design.opaqueSurface)
                .frame(maxWidth: .infinity)
                .frame(height: 360)
        case .videoCard:
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                skeleton(EnglobedTheme.Design.videoCardSize, radius: EnglobedTheme.Design.thumbnailRadius)
                skeleton(CGSize(width: 320, height: 28), radius: 8)
                skeleton(CGSize(width: 240, height: 24), radius: 8)
            }
            .frame(width: EnglobedTheme.Design.videoCardSize.width, alignment: .leading)
        case .videoRow:
            HStack(spacing: EnglobedTheme.Design.space16) {
                skeleton(CGSize(width: 240, height: 135), radius: EnglobedTheme.Design.badgeRadius)
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity)
            .frame(height: 159)
        case .collectionCard:
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                skeleton(
                    CGSize(width: EnglobedTheme.Design.collectionArtworkSize, height: EnglobedTheme.Design.collectionArtworkSize),
                    radius: EnglobedTheme.Design.thumbnailRadius
                )
                skeleton(CGSize(width: 220, height: 28), radius: 8)
                skeleton(CGSize(width: 168, height: 24), radius: 8)
            }
            .frame(width: EnglobedTheme.Design.collectionArtworkSize, alignment: .leading)
        case .songRow:
            HStack(spacing: EnglobedTheme.Design.space16) {
                skeleton(
                    CGSize(width: EnglobedTheme.Design.songArtworkSize, height: EnglobedTheme.Design.songArtworkSize),
                    radius: EnglobedTheme.Design.badgeRadius
                )
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    skeleton(CGSize(width: 320, height: 28), radius: 8)
                    skeleton(CGSize(width: 240, height: 24), radius: 8)
                }
                Spacer(minLength: EnglobedTheme.Design.space16)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity)
            .frame(height: EnglobedTheme.Design.songRowHeight)
        }
    }

    private func skeleton(_ size: CGSize, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
            .frame(width: size.width, height: size.height)
    }

    private func flexibleSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}
