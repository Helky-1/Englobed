import Foundation

public enum YouTubeSearchQuery: Sendable {
    public static let maximumLength = 200

    public static func normalized(_ rawValue: String) -> String? {
        let candidate = rawValue
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard !candidate.isEmpty, candidate.count <= maximumLength else { return nil }
        return candidate
    }

    public static func deduplicationKey(_ rawValue: String) -> String? {
        normalized(rawValue)?.lowercased()
    }
}
