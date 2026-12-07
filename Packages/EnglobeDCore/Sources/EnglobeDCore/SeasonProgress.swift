import Foundation

/// Progression de visionnage d’une saison (compteurs + fraction).
public struct SeasonProgress: Equatable, Sendable {
    public var watched: Int
    public var total: Int

    public init(watched: Int, total: Int) {
        self.watched = max(0, watched)
        self.total = max(0, total)
    }

    public var isComplete: Bool { total > 0 && watched >= total }

    /// 0…1 ; 0 si `total` ≤ 0.
    public var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(watched) / Double(total))
    }
}

/// Calcul en un passage depuis des primitives (ids + saison + flags déjà réalignés).
public enum SeasonProgressCalculator: Sendable {
    /// Progression par numéro de saison. Saison sans épisode → absente (`nil` à la lecture).
    /// La saison 0 est comptée pour elle-même.
    public static func bySeason(
        episodes: [(id: String, season: Int)],
        flags: [Bool]
    ) -> [Int: SeasonProgress] {
        var watchedCounts: [Int: Int] = [:]
        var totals: [Int: Int] = [:]
        for (index, episode) in episodes.enumerated() {
            totals[episode.season, default: 0] += 1
            let seen = index < flags.count && flags[index]
            if seen {
                watchedCounts[episode.season, default: 0] += 1
            } else {
                watchedCounts[episode.season, default: 0] += 0
            }
        }
        var result: [Int: SeasonProgress] = [:]
        for (season, total) in totals where total > 0 {
            result[season] = SeasonProgress(watched: watchedCounts[season] ?? 0, total: total)
        }
        return result
    }

    /// Total série : toutes les saisons sauf 0. `nil` si aucun épisode régulier.
    public static func seriesTotal(
        episodes: [(id: String, season: Int)],
        flags: [Bool]
    ) -> SeasonProgress? {
        var watched = 0
        var total = 0
        for (index, episode) in episodes.enumerated() where episode.season != 0 {
            total += 1
            if index < flags.count, flags[index] { watched += 1 }
        }
        guard total > 0 else { return nil }
        return SeasonProgress(watched: watched, total: total)
    }
}
