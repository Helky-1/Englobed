import Foundation
import StremioKit

extension StreamOption {
    /// Adapte un stream Stremio vers `MediaSource` pour le player / Versions existants.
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

extension MediaSource {
    /// Init helper used by Stremio bridge (MediaSource is otherwise Decodable-only from Jellyfin).
    init(
        id: String,
        name: String?,
        path: String?,
        requiredHttpHeaders: [String: String]?,
        mediaStreams: [MediaStream]?,
        aiostreams: SourceExtension?
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.size = nil
        self.container = nil
        self.requiredHttpHeaders = requiredHttpHeaders
        self.isInfiniteStream = false
        self.mediaStreams = mediaStreams
        self.aiostreams = aiostreams
    }
}
