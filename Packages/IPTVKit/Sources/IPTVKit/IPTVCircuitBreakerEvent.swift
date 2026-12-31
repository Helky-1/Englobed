import Foundation

public enum IPTVCircuitBreakerEvent: Equatable, Sendable {
    case success
    case failure(statusCode: Int?, retryAfter: TimeInterval?, forceOpen: Bool)
    case skip
}

public struct IPTVCircuitBreakerEventOrigin: Equatable, Sendable {
    public let providerId: String
    public let owner: IPTVPlaybackLease.Owner?
    public let resolutionID: UUID?

    public init(
        providerId: String,
        owner: IPTVPlaybackLease.Owner?,
        resolutionID: UUID?
    ) {
        self.providerId = providerId
        self.owner = owner
        self.resolutionID = resolutionID
    }
}

/// Identité courante des flux playback, confinée au MainActor : aucun verrou.
///
/// Chaque identité (owner playback, résolution PlayRequest, résolution Prefetch)
/// est horodatée avec la génération de reset en vigueur lors de sa mise à jour.
/// `updateGeneration(_:)` renouvelle la génération dédiée uniquement lorsque les
/// breakers de lecture sont remplacés : tout résultat calculé avant le reset est
/// alors rejeté, sans effacer les identités elles-mêmes (une opération valide en
/// cours les réhorodate à sa propre mise à jour).
@MainActor
public final class IPTVCircuitBreakerEventValidity {
    public private(set) var generationID: UUID

    private var latestOwner: IPTVPlaybackLease.Owner?
    private var latestOwnerProviderId: String?
    private var ownerGenerationID: UUID
    private var latestPlayRequestResolutionID: UUID?
    private var playRequestGenerationID: UUID
    private var latestPrefetchResolutionID: UUID?
    private var prefetchGenerationID: UUID

    public init(generationID: UUID = UUID()) {
        self.generationID = generationID
        ownerGenerationID = generationID
        playRequestGenerationID = generationID
        prefetchGenerationID = generationID
    }

    public func updatePlayback(
        owner: IPTVPlaybackLease.Owner?,
        providerId: String?
    ) {
        latestOwner = owner
        latestOwnerProviderId = providerId
        ownerGenerationID = generationID
    }

    public func updatePlayRequest(resolutionID: UUID?) {
        latestPlayRequestResolutionID = resolutionID
        playRequestGenerationID = generationID
    }

    public func updatePrefetch(resolutionID: UUID?) {
        latestPrefetchResolutionID = resolutionID
        prefetchGenerationID = generationID
    }

    /// Renouvelle la génération dédiée au reset des breakers de lecture.
    public func updateGeneration(_ newGenerationID: UUID) {
        generationID = newGenerationID
    }

    /// Validité d'une origine immédiatement avant mutation. Une identité dont la
    /// génération est antérieure au reset courant est rejetée.
    public func isCurrent(_ origin: IPTVCircuitBreakerEventOrigin) -> Bool {
        if let owner = origin.owner {
            guard ownerGenerationID == generationID,
                  latestOwner == owner,
                  latestOwnerProviderId == origin.providerId
            else { return false }
            if let resolutionID = origin.resolutionID {
                return playRequestGenerationID == generationID
                    && latestPlayRequestResolutionID == resolutionID
            }
            return true
        } else if let resolutionID = origin.resolutionID {
            return prefetchGenerationID == generationID
                && latestPrefetchResolutionID == resolutionID
        }
        return false
    }
}
