import Foundation

/// Comparaisons en temps constant (évite les fuites timing sur jetons courts).
public enum ConstantTime {
    /// Compare deux chaînes en temps indépendant du contenu (et de l’égalité précoce).
    public static func equal(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        let count = max(aBytes.count, bBytes.count)
        var diff: UInt8 = aBytes.count == bBytes.count ? 0 : 1
        for i in 0..<count {
            let left = i < aBytes.count ? aBytes[i] : 0
            let right = i < bBytes.count ? bBytes[i] : 0
            diff |= left ^ right
        }
        return diff == 0
    }
}
