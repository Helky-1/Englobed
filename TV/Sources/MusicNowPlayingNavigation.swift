import Foundation

enum MusicNowPlayingNavigation {
    static let didClose = Notification.Name("englobed.music-now-playing.did-close")

    static func postDidClose() {
        NotificationCenter.default.post(name: didClose, object: nil)
    }
}
