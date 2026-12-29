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
            EnglobedDesign.background
                .ignoresSafeArea()
            OptionsPanel(title: L("Lyrics"), onDismiss: { dismiss() }) {
                VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                    if let title = store.lyricsSongTitle {
                        Text(title)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(2)
                    }
                    ListRow(title: L("Close"), systemImage: "xmark", action: { dismiss() })

                    VStack(spacing: EnglobedDesign.space16) {
                        TextField(L("Track"), text: $track)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(trackFocused ? EnglobedDesign.ink : EnglobedDesign.primaryText)
                            .padding(EnglobedDesign.space16)
                            .background(
                                trackFocused ? EnglobedDesign.focus : EnglobedDesign.opaqueSurface,
                                in: .rect(cornerRadius: EnglobedDesign.thumbnailRadius)
                            )
                            .focused($trackFocused)
                            .textFieldStyle(.automatic)
                        TextField(L("Artist"), text: $artist)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(artistFocused ? EnglobedDesign.ink : EnglobedDesign.primaryText)
                            .padding(EnglobedDesign.space16)
                            .background(
                                artistFocused ? EnglobedDesign.focus : EnglobedDesign.opaqueSurface,
                                in: .rect(cornerRadius: EnglobedDesign.thumbnailRadius)
                            )
                            .focused($artistFocused)
                            .textFieldStyle(.automatic)
                        Button(L("Search")) {
                            Task { await store.searchLyrics(track: track, artist: artist) }
                        }
                        .font(EnglobedDesign.font(.body, .semibold))
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                        .disabled(track.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if store.lyrics != nil {
                        HStack(spacing: EnglobedDesign.space16) {
                            CircleGlassButton(
                                label: L("Previous"),
                                systemImage: "minus",
                                appearance: .plain,
                                size: 68,
                                action: { store.adjustLyricsOffset(by: -1) }
                            )
                            Text(L("Offset: %@", String(format: "%+.0f s", store.lyricsOffset)))
                                .font(EnglobedDesign.font(.caption1))
                                .foregroundStyle(EnglobedDesign.secondaryText)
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
                                .padding(.top, EnglobedDesign.space64)
                        case .failed(let message):
                            Text(message)
                                .font(EnglobedDesign.font(.body))
                                .foregroundStyle(EnglobedDesign.error)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        case .loaded:
                            if !store.lyricsCandidates.isEmpty {
                                LazyVStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                                    ForEach(store.lyricsCandidates) { candidate in
                                        ListRow(
                                            title: candidate.trackName,
                                            subtitle: candidate.artistName,
                                            action: { store.selectLyrics(candidate) }
                                        )
                                    }
                                }
                            } else if let lyrics = store.lyrics {
                                LazyVStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                                    ForEach(lyrics.lines) { line in
                                        HStack(alignment: .top, spacing: EnglobedDesign.space16) {
                                            if let start = line.startSeconds {
                                                Text(Self.timeText(start))
                                                    .font(EnglobedDesign.mono(.caption1))
                                                    .foregroundStyle(EnglobedDesign.tertiaryText)
                                                    .frame(width: 80, alignment: .trailing)
                                            }
                                            Text(line.text)
                                                .font(EnglobedDesign.font(.body))
                                                .foregroundStyle(EnglobedDesign.primaryText)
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
        .foregroundStyle(EnglobedDesign.primaryText)
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
