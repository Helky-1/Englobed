import Foundation

/// Identifiant appareil stable pour GQL / Usher (header `Device-ID`).
public enum TwitchDeviceID {
    public static let storageKey = "com.englobed.twitch.deviceID"

    public static func current(defaults: UserDefaults = .standard) -> String {
        if let existing = defaults.string(forKey: storageKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty
        {
            return existing
        }
        let created = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(created, forKey: storageKey)
        return created
    }
}
