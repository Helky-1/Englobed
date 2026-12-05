import Foundation

/// Politique pure du cache d’images (paliers, échecs, déduplication, disque).
/// Pas d’UIKit : testable depuis IPTVKit, appliquée par `ImageMemoryCache`.
public enum ImageFetchPolicy {
    /// Grand côté du bitmap décodé. On arrondit vers le haut pour rester net.
    public static let pixelTiers: [Int] = [64, 128, 256, 512]
    public static let negativeCacheTTL: TimeInterval = 10 * 60
    public static let requestTimeout: TimeInterval = 10
    public static let maxConcurrentPerHost = 4
    public static let diskCacheMaxAge: TimeInterval = 7 * 24 * 60 * 60
    /// Horodatage écrit dans la réponse mise en cache disque (survit au redémarrage).
    public static let storedAtHeader = "X-EnglobeD-Stored-At"

    public enum InflightAction: Equatable, Sendable {
        case start
        case join
    }

    /// Plus petit palier ≥ pixels demandés. Au-delà du dernier palier → 512.
    public static func pixelTier(forMaxPixelSize pixels: CGFloat) -> Int {
        guard pixels.isFinite, pixels > 0 else { return pixelTiers[0] }
        let requested = max(Int(pixels.rounded(.up)), 1)
        for tier in pixelTiers where tier >= requested {
            return tier
        }
        return pixelTiers[pixelTiers.count - 1]
    }

    public static func cacheKey(url: URL, maxPixelSize: CGFloat) -> String {
        "\(pixelTier(forMaxPixelSize: maxPixelSize))|\(url.absoluteString)"
    }

    public static func negativeExpiry(from now: Date, ttl: TimeInterval = negativeCacheTTL) -> Date {
        now.addingTimeInterval(ttl)
    }

    /// `nil` = pas d’entrée. Égalité à l’échéance = miss (l’appelant retire la clé).
    public static func isNegativeCacheHit(expiry: Date?, now: Date) -> Bool {
        guard let expiry else { return false }
        return now < expiry
    }

    public static func inflightAction(existingWaiters: Int) -> InflightAction {
        existingWaiters > 0 ? .join : .start
    }

    public static func waiterCountAfterJoin(existing: Int?) -> Int {
        (existing ?? 0) + 1
    }

    /// `nil` : plus aucun waiter — le téléchargement partagé doit être annulé.
    public static func waiterCountAfterLeave(existing: Int) -> Int? {
        let next = existing - 1
        return next > 0 ? next : nil
    }

    public static func canStartHostFetch(inFlight: Int, limit: Int = maxConcurrentPerHost) -> Bool {
        inFlight < max(1, limit)
    }

    public static func diskEntryIsExpired(
        storedAt: Date,
        now: Date,
        maxAge: TimeInterval = diskCacheMaxAge
    ) -> Bool {
        now.timeIntervalSince(storedAt) >= maxAge
    }

    public static func storedAt(fromHeader value: String?) -> Date? {
        guard let value, let seconds = TimeInterval(value) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
