import EnglobeDCore
import StremioKit
import SwiftUI

struct VersionRowView: View {
    let row: VersionRow
    var opening = false
    var showsAddonName = true
    var isResume = false
    var isRecommended = false
    var focusedID: FocusState<String?>.Binding? = nil
    let action: () -> Void

    private var subtitle: String {
        var parts = row.chips.map(\.text)
        if showsAddonName {
            parts.append(row.addonName)
        }
        if let fileDetail = row.fileDetail {
            parts.append(fileDetail)
        }
        if row.isTorrent {
            parts.append(L("Torrent : non lisible sur Apple TV"))
        } else if let detail = row.addonDetail {
            parts.append(detail)
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        rowContent
            .accessibilityLabel(Text(row.accessibilityText))
    }

    @ViewBuilder
    private var rowContent: some View {
        let content = ListRow(
            title: row.headline,
            subtitle: subtitle,
            systemImage: row.isPlayable ? "play.fill" : "xmark.circle",
            isSelected: isResume,
            isEnabled: row.isPlayable,
            isLoading: opening,
            progressAccessibilityLabel: opening ? L("Finding versions") : nil,
            titleLineLimit: 1,
            subtitleLineLimit: 3,
            eyebrow: isRecommended ? L("Recommended source") : nil,
            action: action
        )
        if let focusedID {
            content.focused(focusedID, equals: row.id)
        } else {
            content
        }
    }
}

#if DEBUG
#Preview("Version 4K DV") {
    VersionRowView(row: VersionRow.make(versionPreviewOption(
        name: "Torrentio",
        title: "Film.2160p.WEB-DL.DV.HEVC",
        url: "https://example.invalid/a.mkv"
    )), isResume: true, action: {})
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Version sans méta") {
    VersionRowView(row: VersionRow.make(versionPreviewOption(
        name: "Addon",
        title: "release-sans-meta",
        url: "https://example.invalid/b.mkv"
    )), action: {})
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Torrent seul") {
    VersionRowView(row: VersionRow.make(versionPreviewOption(
        name: "Torrent",
        title: "Film.1080p.WEB-DL",
        url: nil,
        infoHash: "abc"
    )), action: {})
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Ouverture") {
    VersionRowView(row: VersionRow.make(versionPreviewOption(
        name: "Addon",
        title: "Film.1080p.WEB-DL",
        url: "https://example.invalid/c.mkv"
    )), opening: true, action: {})
    .padding()
    .background(EnglobedDesign.background)
}

private func versionPreviewOption(
    name: String,
    title: String,
    url: String?,
    infoHash: String? = nil
) -> StreamOption {
    StreamOption(
        addonID: name,
        addonName: name,
        stream: StremioStream(url: url, title: title, name: name, infoHash: infoHash)
    )
}
#endif
