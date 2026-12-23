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
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            Text(song == nil ? L("New playlist") : L("Add to playlist"))
                .font(Theme.font(Theme.xl, .semibold))

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.px(8)) {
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
                                        .foregroundStyle(Theme.gray400)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(MusicSongMenuRowStyle())
                        }
                    }

                    TextField(L("Playlist name"), text: $title)
                        .focused($titleFocused)
                        .padding(.horizontal, Theme.px(16))
                        .frame(height: Theme.px(52))
                        .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))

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
                    .buttonStyle(SoftPillStyle())
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let failureMessage {
                        Text(failureMessage)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                    }
                }
            }

            Button(L("Cancel")) { dismiss() }
                .buttonStyle(SoftPillStyle())
        }
        .padding(Theme.px(32))
        .frame(width: Theme.px(520))
        .frame(maxHeight: Theme.px(600))
        .task {
            await store.load()
            titleFocused = song == nil || store.playlists.isEmpty
        }
    }
}
