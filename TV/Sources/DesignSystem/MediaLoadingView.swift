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
            RoundedRectangle(cornerRadius: EnglobedDesign.thumbnailRadius, style: .continuous)
                .fill(EnglobedDesign.skeletonSurface)
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.vertical, count: 100, span: 57, spacing: 0)
        case .videoCard:
            VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                flexibleArtwork(aspectRatio: 16 / 9, radius: EnglobedDesign.thumbnailRadius)
                flexibleSkeleton(height: 28)
                flexibleSkeleton(height: 24)
            }
            .containerRelativeFrame(.horizontal, count: 4, spacing: EnglobedDesign.space24)
        case .videoRow:
            HStack(spacing: EnglobedDesign.space16) {
                flexibleArtwork(aspectRatio: 16 / 9, radius: EnglobedDesign.badgeRadius)
                    .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedDesign.space16)
                VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedDesign.space16)
            .frame(maxWidth: .infinity)
        case .collectionCard:
            VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                flexibleArtwork(aspectRatio: 1, radius: EnglobedDesign.thumbnailRadius)
                flexibleSkeleton(height: 28)
                flexibleSkeleton(height: 24)
            }
            .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedDesign.columnSpacing)
        case .songRow:
            HStack(spacing: EnglobedDesign.space16) {
                skeleton(
                    CGSize(width: EnglobedDesign.songArtworkSize, height: EnglobedDesign.songArtworkSize),
                    radius: EnglobedDesign.badgeRadius
                )
                VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                Spacer(minLength: EnglobedDesign.space16)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, EnglobedDesign.space16)
            .frame(maxWidth: .infinity)
        }
    }

    private func skeleton(_ size: CGSize, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(width: size.width, height: size.height)
    }

    private func flexibleArtwork(aspectRatio: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(maxWidth: .infinity)
            .aspectRatio(aspectRatio, contentMode: .fit)
    }

    private func flexibleSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}

#if DEBUG
#Preview("Carte vidéo") {
    MediaLoadingView(kind: .videoCard)
        .frame(width: EnglobedDesign.gridWidth4)
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Ligne Music") {
    MediaLoadingView(kind: .songRow)
        .padding()
        .background(EnglobedDesign.background)
}
#endif
