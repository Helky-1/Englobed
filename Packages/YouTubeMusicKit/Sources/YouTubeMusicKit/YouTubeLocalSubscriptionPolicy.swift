import Foundation
import YouTubeKit

public enum YouTubeLocalSubscriptionPolicy: Sendable {
    public static let limit = 500

    public static func validated(_ entries: [YouTubeLocalSubscription]) -> [YouTubeLocalSubscription] {
        var seen: Set<YouTubeChannelID> = []
        let unique = entries.compactMap { $0.validated() }.filter { entry in
            seen.insert(entry.channelID).inserted
        }
        return Array(unique.prefix(limit))
    }

    public static func adding(
        _ entry: YouTubeLocalSubscription,
        to entries: [YouTubeLocalSubscription]
    ) -> (entries: [YouTubeLocalSubscription], added: Bool) {
        let current = validated(entries)
        guard let candidate = entry.validated() else { return (current, false) }
        guard !current.contains(where: { $0.channelID == candidate.channelID }) else {
            return (current, false)
        }
        guard current.count < limit else { return (current, false) }
        return (current + [candidate], true)
    }

    public static func removing(
        _ channelID: YouTubeChannelID,
        from entries: [YouTubeLocalSubscription]
    ) -> [YouTubeLocalSubscription] {
        validated(entries).filter { $0.channelID != channelID }
    }

    public static func contains(
        _ channelID: YouTubeChannelID,
        in entries: [YouTubeLocalSubscription]
    ) -> Bool {
        entries.contains { $0.channelID == channelID }
    }
}
