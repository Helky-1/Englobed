import Foundation

/// Compteur d’échecs de jeton (toutes connexions confondues) pour une session de pairing.
public struct PairingAttemptLimiter: Sendable {
    public static let defaultMaxInvalidTokens = 5

    public let maxInvalidTokens: Int
    public private(set) var invalidTokenCount: Int

    public init(maxInvalidTokens: Int = Self.defaultMaxInvalidTokens, invalidTokenCount: Int = 0) {
        self.maxInvalidTokens = maxInvalidTokens
        self.invalidTokenCount = invalidTokenCount
    }

    public var isExhausted: Bool {
        invalidTokenCount >= maxInvalidTokens
    }

    /// Enregistre un jeton invalide. Retourne `true` si le plafond est atteint (arrêter le serveur).
    @discardableResult
    public mutating func recordInvalidToken() -> Bool {
        invalidTokenCount += 1
        return isExhausted
    }

    public mutating func reset() {
        invalidTokenCount = 0
    }
}
