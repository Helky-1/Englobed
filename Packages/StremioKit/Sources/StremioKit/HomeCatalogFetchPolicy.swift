import Foundation

/// Politique de concurrence / timeout pour l’accueil Stremio.
/// Extraite pour tests déterministes (ordre, limite par hôte, annulation).
public struct HomeCatalogFetchPolicy: Sendable, Equatable {
    /// Fenêtre globale de requêtes réseau Accueil.
    public var globalConcurrency: Int
    /// Max de requêtes réseau simultanées par `baseURL` (hôte logique addon).
    public var perHostConcurrency: Int
    /// Timeout URLRequest dédié Accueil (plus court que Discover).
    public var timeout: TimeInterval
    /// Une reprise réseau après le premier échec, sans bloquer les autres rangées.
    public var retryFailedOnce: Bool

    public init(
        globalConcurrency: Int = 6,
        perHostConcurrency: Int = 2,
        timeout: TimeInterval = 8,
        retryFailedOnce: Bool = true
    ) {
        self.globalConcurrency = max(1, globalConcurrency)
        self.perHostConcurrency = max(1, perHostConcurrency)
        self.timeout = max(1, timeout)
        self.retryFailedOnce = retryFailedOnce
    }

    /// Défaut produit Accueil.
    public static let home = HomeCatalogFetchPolicy()
}

/// Provenance d’une émission Accueil (instrumentation + SWR + diagnostic).
public enum HomeCatalogSource: String, Sendable, Equatable {
    case cacheFresh
    case cacheStale
    case network
    /// Réponse valide sans metas — le slot UI peut se retirer.
    case empty
    /// Échec (URL, réseau, HTTP, décodage) — le slot UI peut se retirer.
    case failed

    /// Slot sans contenu affichable (vide ou échec).
    public var marksUnavailable: Bool {
        self == .empty || self == .failed
    }
}

/// Une mise à jour de rangée Accueil (ordre stable = index addon/catalogue).
public struct HomeCatalogEmission: Sendable, Equatable {
    public var order: Int
    public var row: CatalogRow
    public var source: HomeCatalogSource
    /// Précision diagnostic (ex. « HTTP 500 », « catalogue vide »).
    public var detail: String?

    public init(order: Int, row: CatalogRow, source: HomeCatalogSource, detail: String? = nil) {
        self.order = order
        self.row = row
        self.source = source
        self.detail = detail
    }

    public var hasItems: Bool { !row.metas.isEmpty }

    public var marksUnavailable: Bool { source.marksUnavailable || !hasItems }
}

/// Fusion ordonnée des rangées Accueil : ordre des placeholders, ignore vide / indisponible.
public enum HomeCatalogSlotMerge: Sendable {
    /// IDs de rangées à afficher (contenu réel), dans l’ordre des placeholders.
    public static func visibleRowIDs(
        placeholderIDs: [String],
        arrivedByID: [String: Bool],
        unavailableIDs: Set<String>
    ) -> [String] {
        placeholderIDs.compactMap { id in
            if unavailableIDs.contains(id) { return nil }
            guard arrivedByID[id] == true else { return nil }
            return id
        }
    }

    /// Placeholders encore utiles : pending ou (optionnel) unavailable discrets.
    /// `keepUnavailable` : garde le slot pour ne pas faire sauter le focus.
    public static func placeholdersAfterResolution(
        placeholderIDs: [String],
        unavailableIDs: Set<String>,
        arrivedIDs: Set<String>,
        keepUnavailable: Bool
    ) -> [String] {
        placeholderIDs.filter { id in
            if arrivedIDs.contains(id) { return false }
            if unavailableIDs.contains(id) { return keepUnavailable }
            return true
        }
    }

    /// Décide si un hôte peut encore prendre un créneau (logique pure).
    public static func canStartNetwork(
        host: String,
        globalInFlight: Int,
        hostInFlight: Int,
        policy: HomeCatalogFetchPolicy
    ) -> Bool {
        globalInFlight < policy.globalConcurrency
            && hostInFlight < policy.perHostConcurrency
    }
}

/// Sémaphore async : plafond global + par hôte pour les seuls appels réseau Accueil.
actor HomeCatalogNetworkGate {
    private let policy: HomeCatalogFetchPolicy
    private var globalInFlight = 0
    private var hostInFlight: [String: Int] = [:]
    private var waiters: [Waiter] = []
    private var nextWaiterID: UInt64 = 0

    private struct Waiter {
        let id: UInt64
        let host: String
        let continuation: CheckedContinuation<Void, Never>
    }

    init(policy: HomeCatalogFetchPolicy) {
        self.policy = policy
    }

    func withPermit<T: Sendable>(host: String, _ work: @Sendable () async -> T) async -> T? {
        let acquired = await acquire(host: host)
        guard acquired else { return nil }
        let result = await work()
        release(host: host)
        return result
    }

    /// `false` si la tâche a été annulée en attendant un créneau.
    private func acquire(host: String) async -> Bool {
        let key = Self.normalize(host)
        while !HomeCatalogSlotMerge.canStartNetwork(
            host: key,
            globalInFlight: globalInFlight,
            hostInFlight: hostInFlight[key, default: 0],
            policy: policy
        ) {
            if Task.isCancelled { return false }
            let waiterID = nextWaiterID
            nextWaiterID &+= 1
            await withTaskCancellationHandler {
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    waiters.append(Waiter(id: waiterID, host: key, continuation: cont))
                }
            } onCancel: {
                Task { await self.cancelWaiter(id: waiterID) }
            }
            if Task.isCancelled { return false }
        }
        if Task.isCancelled { return false }
        globalInFlight += 1
        hostInFlight[key, default: 0] += 1
        return true
    }

    private func cancelWaiter(id: UInt64) {
        guard let idx = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: idx).continuation.resume()
    }

    private func release(host: String) {
        let key = Self.normalize(host)
        globalInFlight = max(0, globalInFlight - 1)
        let next = max(0, hostInFlight[key, default: 0] - 1)
        if next == 0 {
            hostInFlight.removeValue(forKey: key)
        } else {
            hostInFlight[key] = next
        }
        // Réveille le premier waiter qui peut vraiment démarrer (évite un FIFO bloqué par un hôte saturé).
        if let idx = waiters.firstIndex(where: { waiter in
            HomeCatalogSlotMerge.canStartNetwork(
                host: waiter.host,
                globalInFlight: globalInFlight,
                hostInFlight: hostInFlight[waiter.host, default: 0],
                policy: policy
            )
        }) {
            waiters.remove(at: idx).continuation.resume()
        }
    }

    static func normalize(_ host: String) -> String {
        if let url = URL(string: host), let h = url.host, !h.isEmpty {
            return h.lowercased()
        }
        return host.lowercased()
    }
}
