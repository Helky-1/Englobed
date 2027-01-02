import Foundation
import YouTubeMusicKit

enum YouTubeQueueCommand {
    typealias Kind = YouTubeMusicQueueCommandKind

    static let notification = Notification.Name("englobed.youtube.queue-command")
    static let musicNotification = Notification.Name("englobed.youtube.music-queue-command")
    private static let itemKey = "item"
    private static let kindKey = "kind"

    static func post(item: Item, requestID: UUID) {
        NotificationCenter.default.post(
            name: notification,
            object: requestID,
            userInfo: [itemKey: item]
        )
    }

    static func postMusic(item: Item, requestID: UUID, kind: Kind) {
        NotificationCenter.default.post(
            name: musicNotification,
            object: requestID,
            userInfo: [itemKey: item, kindKey: kind]
        )
    }

    static func item(from notification: Notification) -> Item? {
        notification.userInfo?[itemKey] as? Item
    }

    static func kind(from notification: Notification) -> Kind? {
        notification.userInfo?[kindKey] as? Kind
    }

    static func hasKind(from notification: Notification) -> Bool {
        notification.userInfo?[kindKey] != nil
    }
}
