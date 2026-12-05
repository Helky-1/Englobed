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
    /// `current == nil` → première écriture.
    /// `stickySession` + critères déjà posés → jamais de rewrite (évite logo HDR / blank HDMI au zap).
    /// Sinon : rewrite seulement si fréquence ou plage dynamique diffèrent.
    public static func shouldWrite(
        current: DisplayCriteriaSnapshot?,
        next: DisplayCriteriaSnapshot,
        stickySession: Bool = false
    ) -> Bool {
        guard let current else { return true }
        if stickySession { return false }
        if abs(current.frameRate - next.frameRate) > 0.01 { return true }
        if current.isHDR != next.isHDR { return true }
        return false
    }
}
