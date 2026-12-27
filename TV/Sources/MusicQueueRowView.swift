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
        HStack(alignment: .center, spacing: MediaTheme.contentSpacing) {
            Button(action: onReplay) {
                HStack(spacing: MediaTheme.contentSpacing) {
                    RemoteImage(
                        url: URL(string: song.thumbnailURL ?? ""),
                        targetSize: CGSize(
                            width: MediaTheme.songArtworkSize,
                            height: MediaTheme.songArtworkSize
                        )
                    )
                    .frame(
                        width: MediaTheme.songArtworkSize,
                        height: MediaTheme.songArtworkSize
                    )
                    .background(MediaTheme.surfaceElevated)
                    .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                        Text(song.title)
                            .font(MediaTheme.font(.body, .medium))
                            .foregroundStyle(MediaTheme.textPrimary)
                            .lineLimit(1)
                        Text(metaText)
                            .font(MediaTheme.font(.metadata))
                            .foregroundStyle(MediaTheme.textTertiary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, MediaTheme.contentSpacing)
                .frame(maxWidth: .infinity, minHeight: MediaTheme.songRowHeight)
            }
            .buttonStyle(MediaRowStyle())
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
        if let duration = song.durationText {
            parts.append(duration)
        }
        return parts.joined(separator: " • ")
    }
}
