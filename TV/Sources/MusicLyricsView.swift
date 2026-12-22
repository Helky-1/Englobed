import SwiftUI
import YouTubeMusicKit

/// Feuille de paroles d'un titre (LrcLib) : lignes synchronisées horodatées
/// ou texte simple. Affichage statique — la synchronisation pendant la lecture
/// resterait à brancher sur le player.
struct MusicLyricsView: View {
    let store: MusicStore

    @Environment(\.dismiss) private var dismiss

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
                    if let lyrics = store.lyrics {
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
