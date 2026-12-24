import SwiftUI

struct MusicNowPlayingLyricsView: View {
    @Bindable var model: PlayerModel
    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            Text(L("Lyrics"))
                .font(Theme.font(Theme.xl, .semibold))
            if !model.lyrics.isEmpty {
                HStack(spacing: Theme.px(12)) {
                    Button {
                        model.adjustLyricsOffset(by: -1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(Text(L("Previous")))
                    Text(L("Offset: %@", String(format: "%+.0f s", model.lyricsOffset)))
                        .font(Theme.font(Theme.sm))
                        .monospacedDigit()
                    Button {
                        model.adjustLyricsOffset(by: 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(Text(L("Next")))
                }
            }
            if model.isLoadingLyrics {
                HStack(spacing: Theme.px(12)) {
                    ProgressView()
                    Text(L("Loading lyrics…"))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if model.lyrics.isEmpty {
                Text(L("No lyrics available."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                LyricsPanelView(model: model, verticalPadding: Theme.px(24))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable(!model.lyrics.isEmpty)
        .focusRing(focused, radius: Theme.px(8))
    }
}
