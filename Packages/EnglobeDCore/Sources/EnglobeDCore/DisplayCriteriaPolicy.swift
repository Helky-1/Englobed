import Foundation

/// Instantané des critères d’affichage HDMI pertinents pour un zap live.
public struct DisplayCriteriaSnapshot: Equatable, Sendable {
    public var frameRate: Double
    public var isHDR: Bool

    public init(frameRate: Double, isHDR: Bool) {
        self.frameRate = frameRate
        self.isHDR = isHDR
    }
}

/// Décide si `preferredDisplayCriteria` doit être réécrit entre deux chaînes.
public enum DisplayCriteriaPolicy: Sendable {
    /// `current == nil` → première écriture. Même fréquence + même plage → `false`.
    public static func shouldWrite(current: DisplayCriteriaSnapshot?, next: DisplayCriteriaSnapshot) -> Bool {
        guard let current else { return true }
        if abs(current.frameRate - next.frameRate) > 0.01 { return true }
        if current.isHDR != next.isHDR { return true }
        return false
    }
}
