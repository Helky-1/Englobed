import SwiftUI

struct ChapterRow: View {
    @Bindable var model: PlayerModel
    let chapter: PlayerChapter
    let time: String
    let action: () -> Void

    @State private var picture: CGImage?
    @Environment(\.isFocused) private var focused

    var body: some View {
        Button(action: action) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                ZStack {
                    EnglobedTheme.Design.opaqueSurface
                    if let url = chapter.image {
                        CachedImage(url: url, targetSize: CGSize(width: 160, height: 90)) { phase in
                            if case .success(let image) = phase {
                                image.resizable().aspectRatio(contentMode: .fill)
                            }
                        }
                    } else if let picture {
                        Image(decorative: picture, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                }
                .frame(width: 160, height: 90)
                .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                .accessibilityHidden(true)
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
}
