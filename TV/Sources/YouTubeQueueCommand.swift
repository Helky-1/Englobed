import Foundation

enum YouTubeQueueCommand {
    static let notification = Notification.Name("englobed.youtube.queue-command")
    private static let itemKey = "item"

    static func post(item: Item, requestID: UUID) {
        NotificationCenter.default.post(
            name: notification,
            object: requestID,
            userInfo: [itemKey: item]
        )
    }

    static func item(from notification: Notification) -> Item? {
        notification.userInfo?[itemKey] as? Item
    }
}
