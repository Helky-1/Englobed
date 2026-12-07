import Foundation

/// Heure de fin de lecture — pure, sans horloge UI ni UserDefaults.
public enum PlaybackEndTime: Sendable {
    /// Date de fin à partir du temps restant. `nil` si `remainingSeconds` ≤ 0 ou non fini.
    public static func endDate(remainingSeconds: Double, now: Date) -> Date? {
        guard remainingSeconds.isFinite, remainingSeconds > 0 else { return nil }
        return now.addingTimeInterval(remainingSeconds)
    }
}
