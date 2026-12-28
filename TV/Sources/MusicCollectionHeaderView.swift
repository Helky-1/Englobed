import SwiftUI
import YouTubeMusicKit

struct MusicCollectionHeaderView: View {
    let ref: MusicCollectionRef
    let page: MusicCollectionPage?
    let isPreview: Bool
    let focusNamespace: Namespace.ID
    let onPlayAll: () -> Void
    let onShuffle: () -> Void

    private var thumbnail: URL? {
        (page?.thumbnailURL ?? ref.thumbnailURL).flatMap(URL.init(string:))
    }

    private var title: String {
        page.flatMap { $0.title.isEmpty ? nil : $0.title } ?? ref.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            artwork
            if let kindLabel {
                Text(kindLabel)
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            }
            Text(title)
                .font(EnglobedTheme.Design.font(.title2, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let author = page?.author, !author.isEmpty {
                Text(author)
                    .font(EnglobedTheme.Design.font(.body, .medium))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let subtitle = page?.subtitle ?? ref.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let details = detailsText(for: page) {
                Text(details)
                    .font(EnglobedTheme.Design.font(.caption1, .medium))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .monospacedDigit()
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MusicSaveCollectionButtonView(ref: ref, page: page, isPreview: isPreview)
            if let page, !page.playbackTracks.isEmpty {
                HStack(spacing: 20) {
                    PrimaryPlayButton(accessibilityLabel: L("Play all"), action: onPlayAll)
                        .prefersDefaultFocus(true, in: focusNamespace)
                    CircleGlassButton(
                        label: L("Shuffle"),
                        systemImage: "shuffle",
                        action: onShuffle
                    )
                }
                .focusSection()
            }
        }
        .containerRelativeFrame(.horizontal, count: 3, spacing: EnglobedTheme.Design.space24) { width, _ in
            width
        }
    }

    @ViewBuilder
    private var artwork: some View {
        let image = RefonteArtworkView(
            url: thumbnail,
            systemImage: "music.note",
            targetSize: nil
        )
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)

        if ref.kind == .artist {
            image
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.55), radius: 90, y: 40)
        } else {
            image
                .clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous))
                .shadow(color: .black.opacity(0.55), radius: 90, y: 40)
        }
    }

    private var kindLabel: String? {
        switch ref.kind {
        case .album: return L("Album")
        case .playlist: return L("Playlist")
        case .artist: return L("Artist")
        case .station: return L("Mix")
        case .unknown: return nil
        }
    }

    private func detailsText(for page: MusicCollectionPage?) -> String? {
        guard let page else { return nil }
        if let details = page.detailsText, !details.isEmpty { return details }
        let tracks = page.playbackTracks
        guard !tracks.isEmpty else { return nil }
        var parts = [L("%ld titles", tracks.count)]
        if let total = page.totalDurationSeconds {
            parts.append(musicCollectionDurationLabel(total))
        }
        return parts.joined(separator: " • ")
    }
}
