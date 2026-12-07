import Foundation

/// Cumul des sauts lecteur (±N s) — pure, sans UI.
public struct SkipAccumulator: Equatable, Sendable {
    /// Fenêtre d’accumulation / disparition du badge (s).
    public static let window: TimeInterval = 0.8

    /// `Date.addingTimeInterval(0.8)` sur une date absolue retombe ~5e-8 s sous
    /// `window` (pas du Double ~1e-7 s). Sans cette marge, le cumul et le badge
    /// restent ouverts pile à la frontière.
    private static let boundarySlack: TimeInterval = 0.000_001

    public var totalSeconds: Double
    public var lastPressAt: Date

    public init(totalSeconds: Double, lastPressAt: Date) {
        self.totalSeconds = totalSeconds
        self.lastPressAt = lastPressAt
    }

    /// Nouveau cumul : additionne si le dernier appui est dans `window`, sinon repart de `delta`.
    public static func accumulating(
        current: SkipAccumulator?,
        delta: Double,
        now: Date,
        window: TimeInterval = SkipAccumulator.window
    ) -> SkipAccumulator {
        if let current, isInsideWindow(now.timeIntervalSince(current.lastPressAt), window: window) {
            return SkipAccumulator(
                totalSeconds: current.totalSeconds + delta,
                lastPressAt: now
            )
        }
        return SkipAccumulator(totalSeconds: delta, lastPressAt: now)
    }

    /// `true` tant que le badge doit rester visible après le dernier appui.
    public func isVisible(at now: Date, window: TimeInterval = SkipAccumulator.window) -> Bool {
        Self.isInsideWindow(now.timeIntervalSince(lastPressAt), window: window)
    }

    private static func isInsideWindow(_ elapsed: TimeInterval, window: TimeInterval) -> Bool {
        elapsed + boundarySlack < window
    }
}
