import Foundation

enum MusicQueueNavigation {
    static let didClose = Notification.Name("englobed.music-queue.did-close")

    static func postDidClose() {
        NotificationCenter.default.post(name: didClose, object: nil)
    }
}
