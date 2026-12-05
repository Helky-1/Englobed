import Foundation

/// Compteur de pagination du héros Accueil (« 3 / 10 ») — logique pure.
public enum HeroPagination: Sendable {
    /// Libellé « index+1 / count », ou `nil` si hors bornes / vide.
    public static func label(index: Int, count: Int) -> String? {
        guard count > 0, index >= 0, index < count else { return nil }
        return "\(index + 1) / \(count)"
    }

    /// Index suivant (modulo). 0 si `count` ≤ 0.
    public static func nextIndex(current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return (current + 1) % count
    }

    /// Plafond des diapositives héros.
    public static let maxSlides = 10
}
