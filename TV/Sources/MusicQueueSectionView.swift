import SwiftUI
import YouTubeMusicKit

struct MusicQueueSectionView: View {
    let title: String
    let section: MusicQueueSection
    let songs: [MusicSong]
    let focus: FocusState<MusicQueueFocus?>.Binding
    let onReplay: (MusicSong) -> Void
    let onRemove: (MusicSong) -> Void
    let onMove: ((MusicSong, Int) -> Void)?
    let clearTitle: String?
    let clearMessage: String?
    let clearFocus: MusicQueueFocus?
    let onClear: (() -> Void)?

    @State private var showingClearConfirmation = false

    init(
        title: String,
        section: MusicQueueSection,
        songs: [MusicSong],
        focus: FocusState<MusicQueueFocus?>.Binding,
        onReplay: @escaping (MusicSong) -> Void,
        onRemove: @escaping (MusicSong) -> Void,
        onMove: ((MusicSong, Int) -> Void)? = nil,
        clearTitle: String? = nil,
        clearMessage: String? = nil,
        clearFocus: MusicQueueFocus? = nil,
        onClear: (() -> Void)? = nil
    ) {
        self.title = title
        self.section = section
        self.songs = songs
        self.focus = focus
        self.onReplay = onReplay
        self.onRemove = onRemove
        self.onMove = onMove
        self.clearTitle = clearTitle
        self.clearMessage = clearMessage
        self.clearFocus = clearFocus
        self.onClear = onClear
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                Text(title)
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                Spacer()
                if let clearTitle, let clearMessage, let clearFocus, let onClear {
                    Button(clearTitle, action: { showingClearConfirmation = true })
                        .font(EnglobedTheme.Design.font(.caption1, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .destructive))
                        .focused(focus, equals: clearFocus)
                        .confirmationDialog(
                            clearTitle,
                            isPresented: $showingClearConfirmation,
                            titleVisibility: .visible
                        ) {
                            Button(L("Cancel"), role: .cancel, action: {})
                            Button(clearTitle, role: .destructive, action: onClear)
                        } message: {
                            Text(clearMessage)
                        }
                }
            }

            LazyVStack(spacing: EnglobedTheme.Design.space8) {
                ForEach(Array(songs.enumerated()), id: \.element.queueEntryID) { index, song in
                    MusicQueueRowView(
                        section: section,
                        song: song,
                        index: index,
                        count: songs.count,
                        focus: focus,
                        onReplay: { onReplay(song) },
                        onRemove: { onRemove(song) },
                        onMove: onMove.map { move in
                            { offset in move(song, offset) }
                        }
                    )
                }
            }
        }
    }
}
