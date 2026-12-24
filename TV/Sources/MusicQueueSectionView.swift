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
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            HStack(spacing: MediaTheme.contentSpacing) {
                Text(title)
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                Spacer()
                if let clearTitle, let clearMessage, let clearFocus, let onClear {
                    Button(clearTitle, action: { showingClearConfirmation = true })
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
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

            LazyVStack(spacing: MediaTheme.contentSpacing) {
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
        .pagePadding()
    }
}
