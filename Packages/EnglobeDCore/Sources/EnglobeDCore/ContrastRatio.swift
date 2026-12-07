import Foundation

/// Calcul WCAG 2.x du contraste relatif (logique pure, sans UI).
public enum ContrastRatio: Sendable {
    /// Ratio L1/L2 (≥ 1). Composantes sRGB 0…1.
    public static func ratio(
        foreground r1: Double, _ g1: Double, _ b1: Double,
        background r2: Double, _ g2: Double, _ b2: Double
    ) -> Double {
        let l1 = relativeLuminance(r1, g1, b1)
        let l2 = relativeLuminance(r2, g2, b2)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Seuil AA texte normal (< ~18 pt / corps).
    public static let aaNormal: Double = 4.5
    /// Seuil AA grand texte / éléments graphiques non textuels.
    public static let aaLarge: Double = 3.0

    private static func relativeLuminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func channel(_ c: Double) -> Double {
            let v = min(max(c, 0), 1)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}
