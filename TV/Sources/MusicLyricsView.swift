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

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            HStack {
                VStack(alignment: .leading, spacing: Theme.px(4)) {
                    Text(L("Lyrics"))
                        .font(Theme.font(Theme.xl, .semibold))
                    if let title = store.lyricsSongTitle {
                        Text(title)
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Button(L("Close")) { dismiss() }
                    .buttonStyle(SoftPillStyle())
            }

            VStack(spacing: Theme.px(8)) {
                TextField(L("Track"), text: $track)
                    .padding(.horizontal, Theme.px(12))
                    .frame(height: Theme.px(44))
                    .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(8)))
                TextField(L("Artist"), text: $artist)
                    .padding(.horizontal, Theme.px(12))
                    .frame(height: Theme.px(44))
                    .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(8)))
                Button(L("Search")) {
                    Task { await store.searchLyrics(track: track, artist: artist) }
                }
                .buttonStyle(SoftPillStyle())
                .disabled(track.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if store.lyrics != nil {
                HStack(spacing: Theme.px(12)) {
                    Button {
                        store.adjustLyricsOffset(by: -1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(Text(L("Previous")))
                    Text(L("Offset: %@", String(format: "%+.0f s", store.lyricsOffset)))
                        .font(Theme.font(Theme.sm))
                        .monospacedDigit()
                    Button {
                        store.adjustLyricsOffset(by: 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(SoftPillStyle())
                    .accessibilityLabel(Text(L("Next")))
                }
            }

            ScrollView {
                switch store.lyricsPhase {
                case .idle, .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, Theme.px(40))
                case .failed(let message):
                    Text(message)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                case .loaded:
                    if !store.lyricsCandidates.isEmpty {
                        LazyVStack(alignment: .leading, spacing: Theme.px(8)) {
                            ForEach(store.lyricsCandidates) { candidate in
                                Button {
                                    store.selectLyrics(candidate)
                                } label: {
                                    VStack(alignment: .leading, spacing: Theme.px(4)) {
                                        Text(candidate.trackName)
                                            .font(Theme.font(Theme.base, .medium))
                                        Text(candidate.artistName)
                                            .font(Theme.font(Theme.sm))
                                            .foregroundStyle(Theme.gray400)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(RowStyle())
                            }
                        }
                    } else if let lyrics = store.lyrics {
                        LazyVStack(alignment: .leading, spacing: Theme.px(10)) {
                            ForEach(lyrics.lines) { line in
                                HStack(alignment: .top, spacing: Theme.px(12)) {
                                    if let start = line.startSeconds {
                                        Text(Self.timeText(start))
                                            .font(Theme.font(Theme.sm))
                                            .foregroundStyle(Theme.gray500)
                                            .frame(width: Theme.px(52), alignment: .trailing)
                                    }
                                    Text(line.text)
                                        .font(Theme.font(Theme.base))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(Theme.px(32))
        .frame(width: Theme.px(720), height: Theme.px(560))
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
