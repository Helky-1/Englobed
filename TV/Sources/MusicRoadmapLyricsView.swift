import SwiftUI
import YouTubeMusicKit

struct MusicRoadmapLyricsView: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            Text(L("Lyrics"))
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)

            if !model.lyrics.isEmpty {
                HStack(spacing: EnglobedTheme.Design.space16) {
                    CircleGlassButton(
                        label: L("Previous"),
                        systemImage: "minus",
                        appearance: .plain,
                        size: 68,
                        action: { model.adjustLyricsOffset(by: -1) }
                    )
                    Text(L("Offset: %@", String(format: "%+.0f s", model.lyricsOffset)))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .monospacedDigit()
                    CircleGlassButton(
                        label: L("Next"),
                        systemImage: "plus",
                        appearance: .plain,
                        size: 68,
                        action: { model.adjustLyricsOffset(by: 1) }
                    )
                }
            }

            if model.isLoadingLyrics {
                HStack(spacing: EnglobedTheme.Design.space16) {
                    ProgressView()
                        .tint(EnglobedTheme.Design.accent)
                    Text(L("Loading lyrics…"))
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if model.lyrics.isEmpty {
                EnglobedMessageStateView(kind: .empty, message: L("No lyrics available."))
            } else {
                MusicRoadmapLyricsPanelView(model: model)
            }
        }
        .frame(maxWidth: 960, maxHeight: .infinity, alignment: .topLeading)
    }
}
