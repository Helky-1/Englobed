import EnglobeDCore
import StremioKit
import SwiftUI

struct VersionChip: Hashable {
    var text: String
    var symbol: String
}

struct VersionRow: Hashable, Identifiable {
    var id: String
    var option: StreamOption
    var addonID: String
    var headline: String
    var chips: [VersionChip]
    var addonName: String
    var addonDetail: String?
    var fileDetail: String?
    var isPlayable: Bool
    var isTorrent: Bool
    var accessibilityText: String

    static func make(_ option: StreamOption) -> VersionRow {
        let meta = StreamTriage.meta(for: option)
        let resolution = meta.resolution.badge
        let hdr: String? = switch meta.hdr {
        case .dolbyVision: "Dolby Vision"
        case .hdr: meta.hdr.badge
        case .none: nil
        }
        let quality = meta.quality.badge
        let fallback = option.stream.displayLabel
        let headline = VersionHeadline.make(
            resolutionBadge: resolution,
            hdrBadge: hdr,
            qualityBadge: quality,
            fallback: fallback
        )
        var chips: [VersionChip] = []
        if VersionHeadline.qualityRemainsChip(hdrBadge: hdr), let quality, !quality.isEmpty {
            chips.append(VersionChip(text: quality, symbol: "tag"))
        }
        if let codec = meta.encode.badge, !codec.isEmpty {
            chips.append(VersionChip(text: codec, symbol: "film"))
        }
        let rawDetail = option.stream.description ?? option.stream.title
        let addonDetail: String? = {
            guard let rawDetail, !rawDetail.isEmpty, rawDetail != fallback, !option.stream.isTorrentOnly else { return nil }
            return rawDetail
        }()
        let fileDetail: String? = headline == fallback ? nil : fallback
        var spoken = [headline.replacingOccurrences(of: " · ", with: " ")]
        spoken.append(contentsOf: chips.map(\.text))
        spoken.append("addon \(option.addonName)")
        spoken.append(option.isPlayableOnTV ? L("lisible") : L("non lisible"))
        return VersionRow(
            id: option.id,
            option: option,
            addonID: option.addonID,
            headline: headline,
            chips: chips,
            addonName: option.addonName,
            addonDetail: addonDetail,
            fileDetail: fileDetail,
            isPlayable: option.isPlayableOnTV,
            isTorrent: option.stream.isTorrentOnly,
            accessibilityText: spoken.joined(separator: ", ")
        )
    }
}
