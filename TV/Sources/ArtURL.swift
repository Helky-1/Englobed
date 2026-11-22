import Foundation

/// Résout affiches / fonds depuis `MediaItem` (URLs http(s) absolues des bridges).
enum ArtURL {
    static func poster(_ item: MediaItem, height: Int = 672) -> URL? {
        http(item.tag("Primary"))
    }

    static func backdrop(_ item: MediaItem, height: Int = 720) -> URL? {
        http(item.backdropImageTags?.first)
            ?? http(item.parentBackdropImageTags?.first)
    }

    static func still(_ item: MediaItem, height: Int = 540) -> URL? {
        // Épisodes / Twitch / Stremio `tv`|`channel` : le primary est déjà le still paysage.
        if item.isEpisode || item.isTwitch || item.isStremioLive,
           let absolute = http(item.tag("Primary")) {
            return absolute
        }
        return http(item.tag("Thumb"))
            ?? backdrop(item, height: height)
            ?? poster(item, height: height)
    }

    /// Logo titre (TMDB / tags absolus).
    static func logo(_ item: MediaItem, width: Int = 480) -> URL? {
        http(item.tag("Logo"))
    }

    /// Fond série prioritaire pour Up Next / Reprendre.
    static func seriesArtwork(_ item: MediaItem, height: Int = 540) -> URL? {
        backdrop(item, height: height)
            ?? still(item, height: height)
            ?? poster(item, height: height)
    }

    private static func http(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }
}
