import Foundation

public enum YouTubeDiscoveryPageParser: Sendable {
    public static func page(
        from answer: [String: Any],
        limit: Int = 24,
        source: YouTubeDiscoveryPageSource
    ) -> YouTubeDiscoveryPage {
        guard limit > 0 else {
            return YouTubeDiscoveryPage(shelves: [], source: source)
        }
        let nextContinuation = continuation(from: answer)
        let isPersonalizationLimited = containsFeedNudge(in: answer)
        var shelfRenderers: [[String: Any]] = []
        collectShelves(in: answer, into: &shelfRenderers)
        if !shelfRenderers.isEmpty {
            var shelves: [YouTubeDiscoveryShelf] = []
            var seen = Set<String>()
            for (index, renderer) in shelfRenderers.enumerated() {
                let content: Any
                if let value = renderer["contents"] ?? renderer["items"] ?? renderer["content"] {
                    content = value
                } else {
                    content = []
                }
                let title = YouTubeJSON.text(of: renderer["title"])
                let items = YouTubeDiscoveryParser.items(
                    from: ["contents": content],
                    limit: limit
                ).filter { seen.insert($0.id).inserted }
                guard !items.isEmpty else { continue }
                shelves.append(
                    YouTubeDiscoveryShelf(
                        id: "shelf-\(index)-\(title ?? "results")",
                        title: title,
                        items: items
                    )
                )
            }
            if !shelves.isEmpty {
                return YouTubeDiscoveryPage(
                    shelves: shelves,
                    nextContinuation: nextContinuation,
                    source: source,
                    isPersonalizationLimited: isPersonalizationLimited
                )
            }
        }
        let items = YouTubeDiscoveryParser.items(from: answer, limit: limit)
        let shelves: [YouTubeDiscoveryShelf] = items.isEmpty
            ? []
            : [YouTubeDiscoveryShelf(id: "results", items: items)]
        return YouTubeDiscoveryPage(
            shelves: shelves,
            nextContinuation: nextContinuation,
            source: source,
            isPersonalizationLimited: isPersonalizationLimited
        )
    }

    public static func continuation(from answer: [String: Any]) -> String? {
        continuation(in: answer, depth: 0)
    }

    private static func collectShelves(
        in node: Any,
        into shelves: inout [[String: Any]],
        depth: Int = 0
    ) {
        guard depth < 32 else { return }
        if let array = node as? [Any] {
            for value in array {
                collectShelves(in: value, into: &shelves, depth: depth + 1)
            }
            return
        }
        guard let dictionary = node as? [String: Any] else { return }
        if let renderer = dictionary["richShelfRenderer"] as? [String: Any] {
            shelves.append(renderer)
            return
        }
        if let renderer = dictionary["reelShelfRenderer"] as? [String: Any] {
            shelves.append(renderer)
            return
        }
        for value in YouTubeJSON.orderedChildren(dictionary) {
            collectShelves(in: value, into: &shelves, depth: depth + 1)
        }
    }

    private static func continuation(in node: Any, depth: Int) -> String? {
        guard depth < 32 else { return nil }
        if let array = node as? [Any] {
            for value in array {
                if let token = continuation(in: value, depth: depth + 1) {
                    return token
                }
            }
            return nil
        }
        guard let dictionary = node as? [String: Any] else { return nil }
        if let renderer = dictionary["continuationItemRenderer"] as? [String: Any],
           let token = continuationToken(in: renderer) {
            return token
        }
        if let token = YouTubeJSON.dig(dictionary, "nextContinuationData", "continuation") as? String,
           !token.isEmpty {
            return token
        }
        for value in YouTubeJSON.orderedChildren(dictionary) {
            if let token = continuation(in: value, depth: depth + 1) {
                return token
            }
        }
        return nil
    }

    private static func continuationToken(in renderer: [String: Any]) -> String? {
        if let token = YouTubeJSON.dig(
            renderer,
            "continuationEndpoint",
            "continuationCommand",
            "token"
        ) as? String, !token.isEmpty {
            return token
        }
        if let token = YouTubeJSON.dig(
            renderer,
            "button",
            "buttonRenderer",
            "command",
            "continuationCommand",
            "token"
        ) as? String, !token.isEmpty {
            return token
        }
        if let commands = YouTubeJSON.dig(
            renderer,
            "continuationEndpoint",
            "commandExecutorCommand",
            "commands"
        ) as? [[String: Any]] {
            for command in commands {
                if let token = command["continuationCommand"] as? [String: Any],
                   let value = token["token"] as? String,
                   !value.isEmpty {
                    return value
                }
            }
        }
        return nil
    }

    private static func containsFeedNudge(in node: Any, depth: Int = 0) -> Bool {
        guard depth < 32 else { return false }
        if let array = node as? [Any] {
            return array.contains { containsFeedNudge(in: $0, depth: depth + 1) }
        }
        guard let dictionary = node as? [String: Any] else { return false }
        if dictionary["feedNudgeRenderer"] != nil {
            return true
        }
        return YouTubeJSON.orderedChildren(dictionary).contains {
            containsFeedNudge(in: $0, depth: depth + 1)
        }
    }
}
