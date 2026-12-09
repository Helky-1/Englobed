import Foundation

/// Chaînes récemment jouées sur cet Apple TV.
enum RecentChannels {
    private static let limit = 30

    static var ids: [String] { Preferences.stringArray(.liveRecent) ?? [] }

    static func note(_ id: String) {
        Preferences.set(Array(([id] + ids.filter { $0 != id }).prefix(limit)), for: .liveRecent)
        Preferences.set(id, for: .liveLastChannel)
    }
}
