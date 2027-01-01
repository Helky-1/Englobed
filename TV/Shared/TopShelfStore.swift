import Foundation

/// Top Shelf Apple TV : Continue watching / Next up écrits dans l’app group au chargement Home.
/// Images = URLs absolues Stremio / TMDB (pas de serveur médiathèque).
enum TopShelfStore {
    static let group = "group.com.englobed.tv"
    private static let key = "topShelf"

    struct Shelf: Codable {
        var sections: [Section]
    }

    struct Section: Codable {
        var title: String
        var entries: [Entry]
    }

    struct Entry: Codable {
        var id: String
        var title: String
        var image: URL?
        /// How far through it is, 0 to 1, where it's been started.
        var progress: Double?
        var type: String?

        init(id: String, title: String, image: URL?, progress: Double?, type: String? = nil) {
            self.id = id
            self.title = title
            self.image = image
            self.progress = progress
            self.type = type
        }
    }

    static func save(_ shelf: Shelf) {
        guard let defaults = UserDefaults(suiteName: group), let data = try? JSONEncoder().encode(shelf) else { return }
        defaults.set(data, forKey: key)
    }

    static func load() -> Shelf? {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Shelf.self, from: data)
    }

    /// Opens a title's page in the app.
    static func openURL(_ id: String, type: String? = nil) -> URL? {
        contentURL(host: "item", id: id, type: type)
    }
    /// Plays a title in the app, as its page's Play does.
    static func playURL(_ id: String, type: String? = nil) -> URL? {
        contentURL(host: "play", id: id, type: type)
    }

    private static func contentURL(host: String, id: String, type: String?) -> URL? {
        var components = URLComponents()
        components.scheme = "englobed"
        components.host = host
        components.path = "/\(id)"
        if let type {
            components.queryItems = [URLQueryItem(name: "type", value: type)]
        }
        return components.url
    }
}
