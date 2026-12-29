import SwiftUI

struct ChapterRow: View {
    @Bindable var model: PlayerModel
    let chapter: PlayerChapter
    let time: String
    let action: () -> Void

    @State private var picture: CGImage?

    var body: some View {
        Button(action: action) {
            Focused(content: { focused in
                HStack(spacing: EnglobedTheme.Design.space16) {
                    chapterArtwork
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        Text(chapter.name.isEmpty ? L("Chapter %@", "\(chapter.id + 1)") : chapter.name)
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.primaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(time)
                            .font(EnglobedTheme.Design.mono(.caption1, .medium))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.secondaryText)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
                .padding(EnglobedTheme.Design.space16)
                .frame(maxWidth: .infinity, alignment: .leading)
            })
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedTheme.Design.thumbnailRadius),
                appearance: .plain
            )
        )
        .task(id: chapter.id) {
            if chapter.image == nil { picture = await model.picture(at: chapter.start + 2) }
        }
    }

    private static let artworkSize = CGSize(width: 160, height: 90)

    @ViewBuilder
    private var chapterArtwork: some View {
        if let url = chapter.image {
            CachedImage(url: url, targetSize: Self.artworkSize) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: Self.artworkSize.width, height: Self.artworkSize.height)
                        .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                        .accessibilityHidden(true)
                }
            }
        } else if let picture {
            Image(decorative: picture, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: Self.artworkSize.width, height: Self.artworkSize.height)
                .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                .accessibilityHidden(true)
        }
    }
}
