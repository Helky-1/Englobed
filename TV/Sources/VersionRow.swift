import Foundation
import StremioKit
import SwiftUI

struct VersionRow: Hashable, Identifiable {
    var id: String
    var option: StreamOption
    var addonID: String
    var addonName: String
    var qualityBadges: [String]
    var detailBadges: [String]
    var releaseGroup: String?
    var filename: String?
    var isCached: Bool
    var isPlayable: Bool
    var isTorrent: Bool
    var unavailableReason: String?
    var accessibilityText: String

    static func make(_ option: StreamOption) -> VersionRow {
        let meta = StreamTriage.meta(for: option)
        var details = meta.audioBadges
        if let channels = meta.channels.badge { details.append(channels) }
        details.append(contentsOf: meta.languageBadges)
        if let size = meta.fileSize {
            if details.count >= 5 { details = Array(details.prefix(4)) }
            details.append(size.formatted(.byteCount(style: .binary)))
        }
        let detailBadges = Array(details.prefix(5))
        let qualityBadges = Array(meta.badges.prefix(5))
        let rawFilename = option.stream.behaviorHints?.filename
        let trimmedFilename = rawFilename?.trimmingCharacters(in: .whitespacesAndNewlines)
        let filename: String?
        if let trimmedFilename, !trimmedFilename.isEmpty {
            filename = trimmedFilename
        } else {
            filename = nil
        }
        let unavailableReason: String?
        if option.isPlayableOnTV {
            unavailableReason = nil
        } else if option.stream.isTorrentOnly {
            unavailableReason = L("Torrent : non lisible sur Apple TV")
        } else {
            unavailableReason = L("No playable link")
        }
        var spoken = qualityBadges + detailBadges
        spoken.append(option.addonName)
        if let group = meta.releaseGroup { spoken.append(group) }
        if let filename { spoken.append(filename) }
        if meta.isCached { spoken.append(L("Cached")) }
        spoken.append(unavailableReason ?? L("lisible"))
        return VersionRow(
            id: option.id,
            option: option,
            addonID: option.addonID,
            addonName: option.addonName,
            qualityBadges: qualityBadges,
            detailBadges: detailBadges,
            releaseGroup: meta.releaseGroup,
            filename: filename,
            isCached: meta.isCached,
            isPlayable: option.isPlayableOnTV,
            isTorrent: option.stream.isTorrentOnly,
            unavailableReason: unavailableReason,
            accessibilityText: spoken.joined(separator: ", ")
        )
    }
}
