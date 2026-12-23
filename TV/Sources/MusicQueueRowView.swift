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

    private static let artSize = Theme.px(56)

    var body: some View {
        HStack(spacing: Theme.px(8)) {
            Button(action: onReplay) {
                HStack(spacing: Theme.px(12)) {
                    RemoteImage(
                        url: URL(string: song.thumbnailURL ?? ""),
                        targetSize: CGSize(width: Self.artSize, height: Self.artSize)
                    )
                    .frame(width: Self.artSize, height: Self.artSize)
                    .clipShape(.rect(cornerRadius: Theme.px(6)))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Theme.px(2)) {
                        Text(song.title)
                            .font(Theme.font(Theme.base, .medium))
                            .lineLimit(1)
                        Text(metaText)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    Spacer(minLength: Theme.px(8))
                }
                .padding(.horizontal, Theme.px(12))
                .frame(height: Theme.px(72))
            }
            .buttonStyle(RowStyle())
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
        if let duration = song.durationText {
            parts.append(duration)
        }
        return parts.joined(separator: " • ")
    }
}
