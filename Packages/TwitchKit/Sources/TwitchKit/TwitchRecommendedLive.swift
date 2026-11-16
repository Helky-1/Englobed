import Foundation

/// Approximation Helix de « Live channels we think you’ll like ».
enum TwitchRecommendedLive {
    static func seedGameIDs(
        from followedLive: [TwitchStreamDTO],
        topGameIDs: [String] = [],
        maxCount: Int = 8
    ) -> [String] {
        let capped = max(maxCount, 1)
        var counts: [String: Int] = [:]
        for stream in followedLive {
            guard let gameID = stream.gameID, !gameID.isEmpty else { continue }
            counts[gameID, default: 0] += 1
        }
        var seeds = counts
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key < rhs.key
            }
            .map(\.key)

        for gameID in topGameIDs where !seeds.contains(gameID) {
            seeds.append(gameID)
            if seeds.count >= capped { break }
        }
        return Array(seeds.prefix(capped))
    }

    static func preferredLanguages(from followedLive: [TwitchStreamDTO]) -> Set<String> {
        var counts: [String: Int] = [:]
        for stream in followedLive {
            guard let language = stream.language?.lowercased(), !language.isEmpty else { continue }
            counts[language, default: 0] += 1
        }
        return Set(
            counts
                .sorted { lhs, rhs in
                    if lhs.value != rhs.value { return lhs.value > rhs.value }
                    return lhs.key < rhs.key
                }
                .prefix(3)
                .map(\.key)
        )
    }

    static func rank(
        candidates: [TwitchStreamDTO],
        excludeUserIDs: Set<String>,
        preferredLanguages: Set<String>,
        limit: Int
    ) -> [TwitchStreamDTO] {
        let capped = max(limit, 1)
        var seen = Set<String>()
        let filtered = candidates.filter { stream in
            guard !excludeUserIDs.contains(stream.userID) else { return false }
            return seen.insert(stream.userID).inserted
        }
        return filtered
            .sorted { lhs, rhs in
                let lhsLang = preferredLanguages.contains((lhs.language ?? "").lowercased())
                let rhsLang = preferredLanguages.contains((rhs.language ?? "").lowercased())
                if lhsLang != rhsLang { return lhsLang && !rhsLang }
                let lhsViewers = lhs.viewerCount ?? 0
                let rhsViewers = rhs.viewerCount ?? 0
                if lhsViewers != rhsViewers { return lhsViewers > rhsViewers }
                return lhs.userID < rhs.userID
            }
            .prefix(capped)
            .map { $0 }
    }
}
