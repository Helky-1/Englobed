import SwiftUI

struct MusicNowPlayingLyricsView: View {
    @Bindable var model: PlayerModel
    let scrollToLine: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(L("Lyrics"))
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
            if !model.lyrics.isEmpty {
                HStack(spacing: MediaTheme.contentSpacing) {
                    Button {
                        model.adjustLyricsOffset(by: -1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .accessibilityLabel(Text(L("Previous")))
                    Text(L("Offset: %@", String(format: "%+.0f s", model.lyricsOffset)))
                        .font(MediaTheme.font(.metadata))
                        .foregroundStyle(MediaTheme.textSecondary)
                        .monospacedDigit()
                    Button {
                        model.adjustLyricsOffset(by: 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .accessibilityLabel(Text(L("Next")))
                }
            }
            if model.isLoadingLyrics {
                HStack(spacing: MediaTheme.contentSpacing) {
                    ProgressView()
                        .tint(MediaTheme.accent)
                    Text(L("Loading lyrics…"))
                        .font(MediaTheme.font(.body))
                        .foregroundStyle(MediaTheme.textTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if model.lyrics.isEmpty {
                Text(L("No lyrics available."))
                    .font(MediaTheme.font(.body))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                LyricsPanelView(
                    model: model,
                    verticalPadding: MediaTheme.railSpacing,
                    isScrollEnabled: false,
                    externalScroll: scrollToLine,
                    usesMediaStyle: true
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable(!model.lyrics.isEmpty)
        .mediaFocus(.ring, cornerRadius: MediaTheme.rowCornerRadius)
    }
}
