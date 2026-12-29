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

    var body: some View {
        rowButton
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(accessibilityLabel))
    }

    @ViewBuilder
    private var rowButton: some View {
        let button = Button(action: action) {
            Focused { focused in
                VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                    qualityLine(focused: focused)
                    if !row.detailBadges.isEmpty {
                        VersionBadgeLine(badges: row.detailBadges)
                    }
                    metadataContent(focused: focused)
                }
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.vertical, EnglobedDesign.space16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedDesign.thumbnailRadius),
                appearance: .plain,
                isSelected: isResume,
                showsBorder: false
            )
        )
        .disabled(!row.isPlayable)
        if let focusedID {
            button.focused(focusedID, equals: row.id)
        } else {
            button
        }
    }

    private func qualityLine(focused: Bool) -> some View {
        HStack(spacing: EnglobedDesign.space16) {
            if !row.qualityBadges.isEmpty {
                VersionBadgeLine(badges: row.qualityBadges)
            }
            if isRecommended {
                Text(L("Recommended source"))
                    .font(EnglobedDesign.font(.caption1, .semibold))
                    .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
            Spacer(minLength: 0)
            if opening {
                ProgressView()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func metadataContent(focused: Bool) -> some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
            HStack(spacing: EnglobedDesign.space8) {
                if showsAddonName {
                    Text(row.addonName)
                        .font(EnglobedDesign.font(.caption1, .medium))
                        .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let group = row.releaseGroup {
                    Text(group)
                        .font(EnglobedDesign.font(.caption1, .medium))
                        .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                        .lineLimit(1)
                        .fixedSize()
                }
                if row.isCached {
                    Text(L("Cached"))
                        .font(EnglobedDesign.font(.caption1, .medium))
                        .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if let filename = row.filename {
                Text(filename)
                    .font(EnglobedDesign.font(.caption2))
                    .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                    .lineLimit(focused ? 3 : 1)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let reason = row.unavailableReason {
                Text(reason)
                    .font(EnglobedDesign.font(.caption1, .medium))
                    .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var accessibilityLabel: String {
        var parts = [row.accessibilityText]
        if isRecommended { parts.append(L("Recommended source")) }
        if opening { parts.append(L("Finding versions")) }
        return parts.joined(separator: ", ")
    }
}

#if DEBUG
#Preview("Version 4K DV") {
    VersionRowView(row: VersionRow.make(versionPreviewOption(
        name: "Torrentio",
        title: "Film.2160p.WEB-DL.DV.HEVC",
        url: "https://example.invalid/a.mkv"
    )), isResume: true, isRecommended: true, action: {})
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
