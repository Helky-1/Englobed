import SwiftUI
import YouTubeMusicKit

struct MusicPlaylistPickerView: View {
    let song: MusicSong?
    var onFinished: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var store = MusicPlaylistsStore.shared
    @State private var title = ""
    @State private var failureMessage: String?
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(song == nil ? L("New playlist") : L("Add to playlist"))
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)

            ScrollView {
                VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                    if let song {
                        ForEach(store.playlists, id: \.id) { playlist in
                            Button {
                                Task {
                                    let succeeded = await store.add(song, to: playlist.id)
                                    if succeeded {
                                        dismiss()
                                        onFinished()
                                    } else {
                                        failureMessage = L("Couldn't save the playlist.")
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(playlist.title)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(L("%ld titles", playlist.songs.count))
                                        .foregroundStyle(MediaTheme.textTertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(MusicSongMenuRowStyle())
                        }
                    }

                    TextField(L("Playlist name"), text: $title)
                        .focused($titleFocused)
                        .mediaTextField(isFocused: titleFocused)

                    Button(song == nil ? L("Create playlist") : L("Add to playlist")) {
                        Task {
                            let succeeded: Bool
                            if let song {
                                succeeded = await store.create(title: title, songs: [song])
                            } else {
                                succeeded = await store.create(title: title)
                            }
                            if succeeded {
                                dismiss()
                                onFinished()
                            } else {
                                failureMessage = L("Couldn't save the playlist.")
                            }
                        }
                    }
                    .buttonStyle(MediaButtonStyle(kind: .primary))
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let failureMessage {
                        Text(failureMessage)
                            .font(MediaTheme.font(.body))
                            .foregroundStyle(MediaTheme.error)
                    }
                }
            }

            Button(L("Cancel")) { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
        }
        .padding(MediaTheme.railSpacing)
        .frame(width: 780)
        .frame(maxHeight: 900)
        .task {
            await store.load()
            titleFocused = song == nil || store.playlists.isEmpty
        }
    }
}
