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
                .containerRelativeFrame(.vertical) { height, _ in height * 0.57 }
        case .videoCard:
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                flexibleArtwork(aspectRatio: 16 / 9, radius: EnglobedTheme.Design.thumbnailRadius)
                flexibleSkeleton(height: 28)
                flexibleSkeleton(height: 24)
            }
            .containerRelativeFrame(.horizontal, count: 4, spacing: EnglobedTheme.Design.space24) { width, _ in
                width
            }
        case .videoRow:
            HStack(spacing: EnglobedTheme.Design.space16) {
                flexibleArtwork(aspectRatio: 16 / 9, radius: EnglobedTheme.Design.badgeRadius)
                    .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedTheme.Design.space16) { width, _ in
                        width
                    }
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity)
        case .collectionCard:
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                flexibleArtwork(aspectRatio: 1, radius: EnglobedTheme.Design.thumbnailRadius)
                flexibleSkeleton(height: 28)
                flexibleSkeleton(height: 24)
            }
            .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedTheme.Design.columnSpacing) { width, _ in
                width
            }
        case .songRow:
            HStack(spacing: EnglobedTheme.Design.space16) {
                skeleton(
                    CGSize(width: EnglobedTheme.Design.songArtworkSize, height: EnglobedTheme.Design.songArtworkSize),
                    radius: EnglobedTheme.Design.badgeRadius
                )
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                Spacer(minLength: EnglobedTheme.Design.space16)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity)
        }
    }

    private func skeleton(_ size: CGSize, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
            .frame(width: size.width, height: size.height)
    }

    private func flexibleArtwork(aspectRatio: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
            .frame(maxWidth: .infinity)
            .aspectRatio(aspectRatio, contentMode: .fit)
    }

    private func flexibleSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(EnglobedTheme.Design.opaqueSurface)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}
