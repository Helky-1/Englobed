import Foundation

public enum YouTubeRendererFilterPolicy: Sendable {
    public static let blockedRendererKeys: Set<String> = [
        "adSlotRenderer",
        "adRenderer",
        "promotedSparklesVideoRenderer",
        "promotedVideoRenderer",
        "adBreakServiceRenderer",
        "movingThumbnailRenderer",
    ]

    public static func isBlocked(_ rendererKey: String) -> Bool {
        blockedRendererKeys.contains(rendererKey)
    }

    public static func filtered(_ node: Any, depth: Int = 0) -> Any {
        guard depth < 32 else { return node }
        if let dictionary = node as? [String: Any] {
            var result: [String: Any] = [:]
            for (key, value) in dictionary where !isBlocked(key) {
                result[key] = filtered(value, depth: depth + 1)
            }
            return result
        }
        if let array = node as? [Any] {
            return array.map { filtered($0, depth: depth + 1) }
        }
        return node
    }
}
