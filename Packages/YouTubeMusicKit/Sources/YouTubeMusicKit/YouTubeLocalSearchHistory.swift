import Foundation
import YouTubeKit

public enum YouTubeLocalSearchHistory: Sendable {
    public static let limit = 50

    public static func validated(_ queries: [String]) -> [String] {
        var seen: Set<String> = []
        let unique = queries.compactMap { YouTubeSearchQuery.normalized($0) }.filter { query in
            guard let key = YouTubeSearchQuery.deduplicationKey(query) else { return false }
            return seen.insert(key).inserted
        }
        return Array(unique.prefix(limit))
    }

    public static func remembering(_ query: String, in queries: [String]) -> [String] {
        guard let normalized = YouTubeSearchQuery.normalized(query),
              let key = YouTubeSearchQuery.deduplicationKey(normalized) else {
            return validated(queries)
        }
        let remaining = validated(queries).filter {
            YouTubeSearchQuery.deduplicationKey($0) != key
        }
        return Array(([normalized] + remaining).prefix(limit))
    }
}
