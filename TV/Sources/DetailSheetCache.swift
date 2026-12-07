import EnglobeDCore
import StremioKit
import Foundation

// Cache mémoire fiche détail (SWR).
struct CachedDetailSheet {
    var meta: StremioMeta
    var tmdb: TMDBDisplay?
    var seasonPosters: [Int: URL]
}

enum DetailSheetMemory {
    private static let lock = NSLock()
    private static var cache = TimedLRUCache<String, CachedDetailSheet>(capacity: 24, ttl: 10 * 60)

    static func value(for key: String) -> CachedDetailSheet? {
        lock.lock()
        defer { lock.unlock() }
        return cache.value(for: key)
    }

    static func insert(_ sheet: CachedDetailSheet, for key: String) {
        lock.lock()
        defer { lock.unlock() }
        cache.insert(sheet, for: key)
    }
}
