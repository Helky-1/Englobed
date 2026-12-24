import SwiftUI
import YouTubeMusicKit

/// Feuille de paroles d'un titre (LrcLib) : lignes synchronisées horodatées
/// ou texte simple. Affichage statique — la synchronisation pendant la lecture
/// resterait à brancher sur le player.
struct MusicLyricsView: View {
    let store: MusicStore

    @Environment(\.dismiss) private var dismiss
    @State private var track = ""
    @State private var artist = ""
    @FocusState private var trackFocused: Bool
    @FocusState private var artistFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            HStack {
                VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                    Text(L("Lyrics"))
                        .font(MediaTheme.font(.sectionTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
                    if let title = store.lyricsSongTitle {
                        Text(title)
                            .font(MediaTheme.font(.body))
                            .foregroundStyle(MediaTheme.textTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Button(L("Close")) { dismiss() }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
            }

            VStack(spacing: MediaTheme.contentSpacing) {
                TextField(L("Track"), text: $track)
                    .focused($trackFocused)
                    .mediaTextField(isFocused: trackFocused)
                TextField(L("Artist"), text: $artist)
                    .focused($artistFocused)
                    .mediaTextField(isFocused: artistFocused)
                Button(L("Search")) {
                    Task { await store.searchLyrics(track: track, artist: artist) }
                }
                .buttonStyle(MediaButtonStyle(kind: .primary))
                .disabled(track.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if store.lyrics != nil {
                HStack(spacing: MediaTheme.contentSpacing) {
                    Button {
                        store.adjustLyricsOffset(by: -1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .accessibilityLabel(Text(L("Previous")))
                    Text(L("Offset: %@", String(format: "%+.0f s", store.lyricsOffset)))
                        .font(MediaTheme.font(.metadata))
                        .monospacedDigit()
                    Button {
                        store.adjustLyricsOffset(by: 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .accessibilityLabel(Text(L("Next")))
                }
            }

            ScrollView {
                switch store.lyricsPhase {
                case .idle, .loading:
                    MediaLoadingView(kind: .songRow)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 60)
                case .failed(let message):
                    Text(message)
                        .font(MediaTheme.font(.body))
                        .foregroundStyle(MediaTheme.error)
                case .loaded:
                    if !store.lyricsCandidates.isEmpty {
                        LazyVStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                            ForEach(store.lyricsCandidates) { candidate in
                                Button {
                                    store.selectLyrics(candidate)
                                } label: {
                                    VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                                        Text(candidate.trackName)
                                            .font(MediaTheme.font(.body, .medium))
                                            .foregroundStyle(MediaTheme.textPrimary)
                                        Text(candidate.artistName)
                                            .font(MediaTheme.font(.metadata))
                                            .foregroundStyle(MediaTheme.textTertiary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(MediaRowStyle())
                            }
                        }
                    } else if let lyrics = store.lyrics {
                        LazyVStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                            ForEach(lyrics.lines) { line in
                                HStack(alignment: .top, spacing: MediaTheme.contentSpacing) {
                                    if let start = line.startSeconds {
                                        Text(Self.timeText(start))
                                            .font(MediaTheme.font(.metadata))
                                            .foregroundStyle(MediaTheme.textTertiary)
                                            .frame(width: 80, alignment: .trailing)
                                    }
                                    Text(line.text)
                                        .font(MediaTheme.font(.body))
                                        .foregroundStyle(MediaTheme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(MediaTheme.railSpacing)
        .frame(width: 1080, height: 840)
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
