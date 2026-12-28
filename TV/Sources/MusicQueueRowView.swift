import SwiftUI
import YouTubeMusicKit

struct MusicQueueRowView: View {
    let section: MusicQueueSection
    let song: MusicSong
    let index: Int
    let count: Int
    let focus: FocusState<MusicQueueFocus?>.Binding
    let onReplay: () -> Void
    let onRemove: () -> Void
    let onMove: ((Int) -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
            ListRow(
                title: song.title,
                subtitle: metaText,
                metadata: song.durationText,
                isSelected: section == .current,
                artworkURL: URL(string: song.thumbnailURL ?? ""),
                artworkSize: CGSize(width: 84, height: 84),
                artworkFallbackSystemImage: "music.note",
                action: onReplay
            )
            .frame(maxWidth: .infinity)
            .focused(focus, equals: .replay(section: section, queueEntryID: queueEntryID))
            .accessibilityLabel(Text(L("Play %@", song.title)))

            if section == .upNext, let onMove {
                if index > 0 {
                    MusicQueueIconButton(
                        title: L("Move %@ up", song.title),
                        systemName: "arrow.up",
                        focusValue: .moveUp(queueEntryID: queueEntryID),
                        focus: focus,
                        action: { onMove(-1) }
                    )
                }
                if index + 1 < count {
                    MusicQueueIconButton(
                        title: L("Move %@ down", song.title),
                        systemName: "arrow.down",
                        focusValue: .moveDown(queueEntryID: queueEntryID),
                        focus: focus,
                        action: { onMove(1) }
                    )
                }
            }

            MusicQueueIconButton(
                title: L("Remove %@", song.title),
                systemName: "minus.circle",
                focusValue: .remove(section: section, queueEntryID: queueEntryID),
                focus: focus,
                action: onRemove
            )
        }
        .id(section.rowID(for: queueEntryID))
    }

    private var queueEntryID: String {
        song.queueEntryID
    }

    private var metaText: String {
        var parts: [String] = []
        if !song.artistsText.isEmpty {
            parts.append(song.artistsText)
        }
        if let album = song.album, !album.isEmpty {
            parts.append(album)
        }
        return parts.joined(separator: " • ")
    }
}
