import Foundation

/// Bornes de prefetch (EPG / logos) autour d’un index absolu — sans matérialiser le catalogue.
public enum LiveTVViewportPrefetch: Sendable {
    /// `offset` + `limit` pour une page ; `nil` si hors catalogue.
    public static func pageBounds(
        around index: Int,
        endIndex: Int? = nil,
        ahead: Int,
        behind: Int,
        totalCount: Int
    ) -> (offset: Int, limit: Int)? {
        guard totalCount > 0 else { return nil }
        let safeAhead = max(0, ahead)
        let safeBehind = max(0, behind)
        let lo = max(0, index - safeBehind)
        let focusEnd = max(endIndex ?? index, index)
        let hi = min(totalCount, focusEnd + safeAhead)
        guard lo < hi else { return nil }
        return (lo, hi - lo)
    }
}
