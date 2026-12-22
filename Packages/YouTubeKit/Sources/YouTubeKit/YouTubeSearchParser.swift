import Foundation

public enum YouTubeSearchParser: Sendable {
    public static func items(
        from answer: [String: Any],
        limit: Int = 20
    ) -> [YouTubeUpNextItem] {
        guard limit > 0 else { return [] }
        guard let sections = dig(
            answer,
            "contents",
            "twoColumnSearchResultsRenderer",
            "primaryContents",
            "sectionListRenderer",
            "contents"
        ) as? [[String: Any]] else {
            return Array(YouTubeUpNextParser.items(from: answer).prefix(limit))
        }

        var found: [YouTubeUpNextItem] = []
        for section in sections {
            guard let contents = (section["itemSectionRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] else {
                continue
            }
            for content in contents {
                found.append(contentsOf: YouTubeUpNextParser.items(from: content))
            }
        }

        var seen = Set<String>()
        return Array(found.filter { seen.insert($0.videoID.rawValue).inserted }.prefix(limit))
    }

    private static func dig(_ node: [String: Any], _ keys: String...) -> Any? {
        var current: Any? = node
        for key in keys {
            guard let dict = current as? [String: Any] else { return nil }
            current = dict[key]
        }
        return current
    }
}
