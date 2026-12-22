import Foundation

enum YouTubeJSON: Sendable {
    private static let preferredKeys = [
        "contents",
        "content",
        "tabs",
        "primaryContents",
        "secondaryContents",
        "twoColumnBrowseResultsRenderer",
        "twoColumnSearchResultsRenderer",
        "twoColumnWatchNextResults",
        "singleColumnWatchNextResults",
        "tabRenderer",
        "sectionListRenderer",
        "itemSectionRenderer",
        "richGridRenderer",
        "richSectionRenderer",
        "richItemRenderer",
        "richShelfRenderer",
        "reelShelfRenderer",
        "shelfRenderer",
        "gridShelfViewModel",
        "secondaryResultsRenderer",
        "playlistVideoListRenderer",
        "items",
        "onResponseReceivedActions",
        "onResponseReceivedCommands",
        "appendContinuationItemsAction",
        "reloadContinuationItemsCommand",
        "continuationContents",
    ]

    static func orderedChildren(_ dictionary: [String: Any]) -> [Any] {
        var keys = Set<String>()
        var values: [Any] = []
        for key in preferredKeys {
            guard let value = dictionary[key] else { continue }
            keys.insert(key)
            values.append(value)
        }
        for key in dictionary.keys.sorted() where !keys.contains(key) {
            if let value = dictionary[key] {
                values.append(value)
            }
        }
        return values
    }

    static func text(of object: Any?) -> String? {
        if let string = object as? String {
            return string.isEmpty ? nil : string
        }
        guard let dictionary = object as? [String: Any] else { return nil }
        if let content = dictionary["content"] as? String, !content.isEmpty {
            return content
        }
        if let simple = dictionary["simpleText"] as? String, !simple.isEmpty {
            return simple
        }
        guard let runs = dictionary["runs"] as? [[String: Any]] else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined()
        return joined.isEmpty ? nil : joined
    }

    static func dig(_ node: [String: Any], _ keys: String...) -> Any? {
        var current: Any? = node
        for key in keys {
            guard let dictionary = current as? [String: Any] else { return nil }
            current = dictionary[key]
        }
        return current
    }
}
