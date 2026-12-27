import Foundation

@MainActor
enum MusicQueueNavigation {
    enum Origin: String, Sendable {
        case header
        case miniPlayer
        case nowPlaying
    }

    static let didClose = Notification.Name("englobed.music-queue.did-close")
    private static var pendingOrigin: Origin?

    static func postDidOpen(from origin: Origin) {
        pendingOrigin = origin
    }

    static func postDidClose() {
        let origin = pendingOrigin
        pendingOrigin = nil
        NotificationCenter.default.post(name: didClose, object: origin)
    }

    static func origin(from notification: Notification) -> Origin? {
        notification.object as? Origin
    }
}
