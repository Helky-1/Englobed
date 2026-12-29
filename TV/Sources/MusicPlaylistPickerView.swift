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
        ZStack {
            EnglobedDesign.background
                .ignoresSafeArea()
            OptionsPanel(
                title: song == nil ? L("New playlist") : L("Add to playlist"),
                onDismiss: { dismiss() }
            ) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                        if let song {
                            ForEach(store.playlists, id: \.id) { playlist in
                                ListRow(
                                    title: playlist.title,
                                    metadata: L("%ld titles", playlist.songs.count),
                                    showsChevron: true,
                                    action: {
                                        Task {
                                            let succeeded = await store.add(song, to: playlist.id)
                                            if succeeded {
                                                dismiss()
                                                onFinished()
                                            } else {
                                                failureMessage = L("Couldn't save the playlist.")
                                            }
                                        }
                                    }
                                )
                            }
                        }

                        TextField(L("Playlist name"), text: $title)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(titleFocused ? EnglobedDesign.ink : EnglobedDesign.primaryText)
                            .padding(EnglobedDesign.space16)
                            .background(
                                titleFocused ? EnglobedDesign.focus : EnglobedDesign.opaqueSurface,
                                in: .rect(cornerRadius: EnglobedDesign.thumbnailRadius)
                            )
                            .focused($titleFocused)
                            .textFieldStyle(.automatic)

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
                        .font(EnglobedDesign.font(.body, .semibold))
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space16)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let failureMessage {
                            Text(failureMessage)
                                .font(EnglobedDesign.font(.body))
                                .foregroundStyle(EnglobedDesign.error)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ListRow(title: L("Cancel"), systemImage: "xmark", action: { dismiss() })
                    }
                }
                .scrollClipDisabled()
            }
        }
        .foregroundStyle(EnglobedDesign.primaryText)
        .task(id: song?.queueEntryID) {
            await store.load()
            titleFocused = song == nil || store.playlists.isEmpty
        }
    }
}
