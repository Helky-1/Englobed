import SwiftUI
import YouTubeMusicKit

struct MusicLyricsView: View {
    let store: MusicStore

    @Environment(\.dismiss) private var dismiss
    @State private var track = ""
    @State private var artist = ""
    @FocusState private var trackFocused: Bool
    @FocusState private var artistFocused: Bool

    var body: some View {
        ZStack {
            EnglobedTheme.Design.background
                .ignoresSafeArea()
            OptionsPanel(title: L("Lyrics"), onDismiss: { dismiss() }) {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    if let title = store.lyricsSongTitle {
                        Text(title)
                            .font(EnglobedTheme.Design.font(.body))
                            .foregroundStyle(EnglobedTheme.Design.secondaryText)
                            .lineLimit(2)
                    }
                    ListRow(title: L("Close"), systemImage: "xmark", action: { dismiss() })

                    VStack(spacing: EnglobedTheme.Design.space16) {
                        TextField(L("Track"), text: $track)
                            .font(EnglobedTheme.Design.font(.body))
                            .foregroundStyle(trackFocused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.primaryText)
                            .padding(EnglobedTheme.Design.space16)
                            .background(
                                trackFocused ? EnglobedTheme.Design.focus : EnglobedTheme.Design.opaqueSurface,
                                in: .rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
                            )
                            .focused($trackFocused)
                            .textFieldStyle(.automatic)
                        TextField(L("Artist"), text: $artist)
                            .font(EnglobedTheme.Design.font(.body))
                            .foregroundStyle(artistFocused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.primaryText)
                            .padding(EnglobedTheme.Design.space16)
                            .background(
                                artistFocused ? EnglobedTheme.Design.focus : EnglobedTheme.Design.opaqueSurface,
                                in: .rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
                            )
                            .focused($artistFocused)
                            .textFieldStyle(.automatic)
                        Button(L("Search")) {
                            Task { await store.searchLyrics(track: track, artist: artist) }
                        }
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                        .disabled(track.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if store.lyrics != nil {
                        HStack(spacing: EnglobedTheme.Design.space16) {
                            CircleGlassButton(
                                label: L("Previous"),
                                systemImage: "minus",
                                appearance: .plain,
                                size: 68,
                                action: { store.adjustLyricsOffset(by: -1) }
                            )
                            Text(L("Offset: %@", String(format: "%+.0f s", store.lyricsOffset)))
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                .monospacedDigit()
                            CircleGlassButton(
                                label: L("Next"),
                                systemImage: "plus",
                                appearance: .plain,
                                size: 68,
                                action: { store.adjustLyricsOffset(by: 1) }
                            )
                        }
                    }

                    ScrollView {
                        switch store.lyricsPhase {
                        case .idle, .loading:
                            MusicLoadingNotice(title: L("Loading lyrics…"), showsProgress: true)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, EnglobedTheme.Design.space64)
                        case .failed(let message):
                            Text(message)
                                .font(EnglobedTheme.Design.font(.body))
                                .foregroundStyle(EnglobedTheme.Design.error)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        case .loaded:
                            if !store.lyricsCandidates.isEmpty {
                                LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                                    ForEach(store.lyricsCandidates) { candidate in
                                        ListRow(
                                            title: candidate.trackName,
                                            subtitle: candidate.artistName,
                                            action: { store.selectLyrics(candidate) }
                                        )
                                    }
                                }
                            } else if let lyrics = store.lyrics {
                                LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                                    ForEach(lyrics.lines) { line in
                                        HStack(alignment: .top, spacing: EnglobedTheme.Design.space16) {
                                            if let start = line.startSeconds {
                                                Text(Self.timeText(start))
                                                    .font(EnglobedTheme.Design.mono(.caption1))
                                                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                                    .frame(width: 80, alignment: .trailing)
                                            }
                                            Text(line.text)
                                                .font(EnglobedTheme.Design.font(.body))
                                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
            }
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
