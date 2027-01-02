import Foundation

public struct YouTubeProgress: Codable, Equatable, Sendable {
    public let positionMs: Double
    public let durationMs: Double
    public let updatedAt: TimeInterval

    public init(positionMs: Double, durationMs: Double, updatedAt: TimeInterval) {
        self.positionMs = positionMs
        self.durationMs = durationMs
        self.updatedAt = updatedAt
    }
}

public enum YouTubeProgressPolicy: Sendable {
    public static let minimumResumeMs = 5_000.0
    public static let completedRatio = 0.95

    public static func shouldStore(positionMs: Double, durationMs: Double) -> Bool {
        guard positionMs.isFinite, durationMs.isFinite,
              positionMs > 0, durationMs > 0 else {
            return false
        }
        return positionMs < durationMs * completedRatio
    }

    public static func resumeMs(for progress: YouTubeProgress) -> Double? {
        guard shouldStore(positionMs: progress.positionMs, durationMs: progress.durationMs),
              progress.positionMs >= minimumResumeMs else {
            return nil
        }
        return progress.positionMs
    }

    /// Pourcentage de lecture borné entre 0 et 100, depuis une position et une
    /// durée en ms ; nil si l'une des deux est absente ou invalide.
    public static func percentage(positionMs: Double, durationMs: Double) -> Double? {
        guard positionMs.isFinite, durationMs.isFinite,
              positionMs > 0, durationMs > 0 else {
            return nil
        }
        return min(100, max(0, positionMs / durationMs * 100))
    }

    public static func evictingOldest(
        _ entries: [String: YouTubeProgress],
        limit: Int
    ) -> [String: YouTubeProgress] {
        guard limit >= 0 else { return [:] }
        guard entries.count > limit else { return entries }
        let oldestKeys = entries.sorted { lhs, rhs in
            if lhs.value.updatedAt == rhs.value.updatedAt {
                return lhs.key < rhs.key
            }
            return lhs.value.updatedAt < rhs.value.updatedAt
        }.prefix(entries.count - limit).map(\.key)

        var result = entries
        for key in oldestKeys {
            result.removeValue(forKey: key)
        }
        return result
    }
}
