import Foundation

/// Cumul des sauts lecteur (±N s) — pure, sans UI.
public struct SkipAccumulator: Equatable, Sendable {
    /// Fenêtre d’accumulation / disparition du badge (s).
    public static let window: TimeInterval = 0.8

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
        if let current, now.timeIntervalSince(current.lastPressAt) < window {
            return SkipAccumulator(
                totalSeconds: current.totalSeconds + delta,
                lastPressAt: now
            )
        }
        return SkipAccumulator(totalSeconds: delta, lastPressAt: now)
    }

    /// `true` tant que le badge doit rester visible après le dernier appui.
    public func isVisible(at now: Date, window: TimeInterval = SkipAccumulator.window) -> Bool {
        now.timeIntervalSince(lastPressAt) < window
    }
}
