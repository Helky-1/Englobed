import SwiftUI
import YouTubeMusicKit

struct MusicRoadmapLyricsView: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(L("Lyrics"))
                .font(EnglobedDesign.font(.headline, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)

            if !model.lyrics.isEmpty {
                HStack(spacing: EnglobedDesign.space16) {
                    CircleGlassButton(
                        label: L("Previous"),
                        systemImage: "minus",
                        appearance: .plain,
                        size: 68,
                        action: { model.adjustLyricsOffset(by: -1) }
                    )
                    Text(L("Offset: %@", String(format: "%+.0f s", model.lyricsOffset)))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.secondaryText)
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
                HStack(spacing: EnglobedDesign.space16) {
                    ProgressView()
                        .tint(EnglobedDesign.accent)
                    Text(L("Loading lyrics…"))
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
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
