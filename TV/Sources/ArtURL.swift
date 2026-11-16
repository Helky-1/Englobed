import Foundation

/// Résout une affiche / fond sans dépendre d’un serveur Jellyfin (URLs Stremio absolues).
enum ArtURL {
    static func poster(_ item: Item, client: JellyfinClient?, height: Int = 672) -> URL? {
        if let absolute = http(item.tag("Primary")) { return absolute }
        return client?.poster(item, height: height)
    }

    static func backdrop(_ item: Item, client: JellyfinClient?, height: Int = 720) -> URL? {
        if let absolute = http(item.backdropImageTags?.first) { return absolute }
        if let absolute = http(item.parentBackdropImageTags?.first) { return absolute }
        return client?.backdrop(item, height: height)
    }

    static func still(_ item: Item, client: JellyfinClient?, height: Int = 540) -> URL? {
        if item.isEpisode || item.isTwitch, let absolute = http(item.tag("Primary")) { return absolute }
        return client?.still(item, height: height) ?? poster(item, client: client, height: height)
    }

    /// Logo titre (TMDB / tags), pour les cartes Logo & Artwork façon EngloB Up Next.
    static func logo(_ item: Item, client: JellyfinClient?, width: Int = 480) -> URL? {
        if let absolute = http(item.tag("Logo")) { return absolute }
        return client?.logo(item, width: width)
    }

    /// Fond série prioritaire pour les cartes Up Next / Reprendre la lecture.
    static func seriesArtwork(_ item: Item, client: JellyfinClient?, height: Int = 540) -> URL? {
        backdrop(item, client: client, height: height)
            ?? still(item, client: client, height: height)
            ?? poster(item, client: client, height: height)
    }

    private static func http(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }
}
