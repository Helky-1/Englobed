import Foundation
import StremioKit

extension StreamOption {
    /// Adapte un stream Stremio vers `MediaSource` pour le player / Versions.
    func asMediaSource() -> MediaSource {
        var source = MediaSource(
            id: id,
            name: "\(addonName) · \(stream.displayLabel)",
            path: stream.url,
            requiredHttpHeaders: stream.requestHeaders.isEmpty ? nil : stream.requestHeaders,
            mediaStreams: nil,
            aiostreams: SourceExtension(
                id: id,
                name: "\(addonName) · \(stream.displayLabel)",
                description: stream.description ?? stream.title,
                ytId: stream.ytId,
                bingeGroup: stream.behaviorHints?.bingeGroup,
                filename: stream.behaviorHints?.filename
            )
        )
        if stream.isTorrentOnly {
            source.path = nil
            if var ext = source.aiostreams {
                ext.description = L("Torrent : non lisible sur Apple TV")
                source.aiostreams = ext
            }
        }
        return source
    }

    var isPlayableOnTV: Bool { stream.isHTTPPlayable }
}
