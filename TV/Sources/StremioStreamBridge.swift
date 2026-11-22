import Foundation
import StremioKit

extension StreamOption {
    /// Adapte un stream Stremio vers `MediaSource` pour le player / Versions.
    func asMediaSource() -> MediaSource {
        let path = stream.playbackURL
        var source = MediaSource(
            id: id,
            name: "\(addonName) · \(stream.displayLabel)",
            path: path,
            requiredHttpHeaders: stream.requestHeaders.isEmpty ? nil : stream.requestHeaders,
            mediaStreams: nil,
            extra: SourceMetadata(
                id: id,
                name: "\(addonName) · \(stream.displayLabel)",
                description: stream.description ?? stream.title,
                ytId: stream.ytId,
                bingeGroup: stream.behaviorHints?.bingeGroup,
                filename: stream.behaviorHints?.filename
            )
        )
        if stream.isTorrentOnly || path == nil {
            source.path = nil
            if stream.isTorrentOnly, var ext = source.extra {
                ext.description = L("Torrent : non lisible sur Apple TV")
                source.extra = ext
            }
        }
        return source
    }

    var isPlayableOnTV: Bool { stream.isHTTPPlayable }
}
