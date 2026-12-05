import Foundation

/// Teinte stable pour la tuile de repli d’un logo de chaîne (hash du nom → 0…1).
public enum ChannelLogoTint: Sendable {
    /// Teinte HSB 0…1. Même nom → même teinte ; nom vide → teinte par défaut fixe.
    public static func hue(forName name: String) -> Double {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0.58 }
        var hash: UInt64 = 5_381
        for byte in trimmed.utf8 {
            hash = hash &+ (hash &<< 5) &+ UInt64(byte)
        }
        return Double(hash % 360) / 360.0
    }
}
