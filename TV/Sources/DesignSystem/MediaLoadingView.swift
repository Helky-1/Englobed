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
            RoundedRectangle(cornerRadius: MediaTheme.cardCornerRadius, style: .continuous)
                .fill(MediaTheme.surface)
                .frame(maxWidth: .infinity)
                .frame(height: 360)
        case .videoCard:
            VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                skeleton(MediaTheme.videoCardSize, radius: MediaTheme.cardCornerRadius)
                skeleton(CGSize(width: 320, height: 28), radius: 8)
                skeleton(CGSize(width: 240, height: 24), radius: 8)
            }
            .frame(width: MediaTheme.videoCardSize.width, alignment: .leading)
        case .videoRow:
            HStack(spacing: MediaTheme.contentSpacing) {
                skeleton(CGSize(width: 240, height: 135), radius: MediaTheme.badgeCornerRadius)
                VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                    flexibleSkeleton(height: 28)
                    flexibleSkeleton(height: 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, MediaTheme.contentSpacing)
            .frame(maxWidth: .infinity)
            .frame(height: 159)
        case .collectionCard:
            VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                skeleton(
                    CGSize(width: MediaTheme.collectionArtworkSize, height: MediaTheme.collectionArtworkSize),
                    radius: MediaTheme.cardCornerRadius
                )
                skeleton(CGSize(width: 220, height: 28), radius: 8)
                skeleton(CGSize(width: 168, height: 24), radius: 8)
            }
            .frame(width: MediaTheme.collectionArtworkSize, alignment: .leading)
        case .songRow:
            HStack(spacing: MediaTheme.contentSpacing) {
                skeleton(
                    CGSize(width: MediaTheme.songArtworkSize, height: MediaTheme.songArtworkSize),
                    radius: MediaTheme.badgeCornerRadius
                )
                VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                    skeleton(CGSize(width: 320, height: 28), radius: 8)
                    skeleton(CGSize(width: 240, height: 24), radius: 8)
                }
                Spacer(minLength: MediaTheme.contentSpacing)
                skeleton(CGSize(width: 64, height: 24), radius: 8)
            }
            .padding(.horizontal, MediaTheme.contentSpacing)
            .frame(maxWidth: .infinity)
            .frame(height: MediaTheme.songRowHeight)
        }
    }

    private func skeleton(_ size: CGSize, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(MediaTheme.surfaceElevated)
            .frame(width: size.width, height: size.height)
    }

    private func flexibleSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(MediaTheme.surfaceElevated)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}
