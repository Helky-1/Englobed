import Foundation

/// Progression d’un programme EPG — pure, sans horloge UI.
public enum ProgrammeProgress: Sendable {
    /// Fraction clampée dans `0...1`. `0` si `end <= start`.
    public static func fraction(start: Date, end: Date, now: Date) -> Double {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return 0 }
        let raw = now.timeIntervalSince(start) / span
        return min(1, max(0, raw))
    }

    /// Minutes restantes arrondies au supérieur. Jamais négatif.
    public static func minutesLeft(end: Date, now: Date) -> Int {
        let seconds = end.timeIntervalSince(now)
        guard seconds > 0 else { return 0 }
        return Int((seconds / 60).rounded(.up))
    }
}
