import Foundation

/// Catégorie d'erreur normalisée d'un appel addon, sans données sensibles.
/// Une annulation n'est jamais une erreur affichable à l'utilisateur.
public enum AddonErrorKind: String, Sendable, Equatable {
    /// URL de requête non construisable (base invalide).
    case invalidURL
    /// Erreur réseau (timeout, hors ligne, DNS, connexion perdue).
    case network
    /// Réponse HTTP hors 2xx.
    case http
    /// Décodage JSON invalide.
    case decoding
    /// Opération annulée — jamais présentée comme une erreur.
    case cancelled
}

/// Échec d'un addon identifié, exploitable par la couche UI.
/// N'expose jamais de jeton, d'URL privée, d'identifiant de session ou de donnée de requête.
public struct AddonFailure: Sendable, Equatable {
    public var addonID: String
    public var addonName: String
    public var kind: AddonErrorKind
    /// Détail technique redacted (ex. « HTTP 500 », « timeout »).
    public var detail: String?

    public init(addonID: String, addonName: String, kind: AddonErrorKind, detail: String? = nil) {
        self.addonID = addonID
        self.addonName = addonName
        self.kind = kind
        self.detail = detail
    }

    /// Une annulation n'est jamais affichée à l'utilisateur.
    public var isCancellation: Bool { kind == .cancelled }

    /// Retry pertinent : erreur transitoire réseau / HTTP. Pas pour URL invalide, décodage ou annulation.
    public var isRetryable: Bool {
        switch kind {
        case .network, .http: return true
        case .invalidURL, .decoding, .cancelled: return false
        }
    }

    /// Construit un échec typé depuis une `Error` réseau/décodage, avec le contexte addon.
    public static func from(_ error: Error, addonID: String, addonName: String) -> AddonFailure {
        if error is CancellationError {
            return AddonFailure(addonID: addonID, addonName: addonName, kind: .cancelled, detail: "annulé")
        }
        if let urlError = error as? URLError {
            if urlError.code == .cancelled {
                return AddonFailure(addonID: addonID, addonName: addonName, kind: .cancelled, detail: "annulé")
            }
            return AddonFailure(addonID: addonID, addonName: addonName, kind: .network, detail: stremioURLErrorDetail(urlError))
        }
        if error is DecodingError {
            return AddonFailure(addonID: addonID, addonName: addonName, kind: .decoding, detail: "JSON invalide")
        }
        return AddonFailure(addonID: addonID, addonName: addonName, kind: .network, detail: "échec réseau")
    }
}

/// Détail redacted d'une `URLError` (diagnostic, jamais d'URL ni de jeton).
func stremioURLErrorDetail(_ error: URLError) -> String {
    switch error.code {
    case .timedOut: return "timeout"
    case .notConnectedToInternet: return "hors ligne"
    case .cannotFindHost, .dnsLookupFailed: return "hôte introuvable"
    case .cannotConnectToHost: return "connexion refusée"
    case .networkConnectionLost: return "connexion perdue"
    case .cancelled: return "annulé"
    default: return "URLError \(error.code.rawValue)"
    }
}

// MARK: - Catalogues

/// Issue d'une page de catalogue (un seul addon).
/// Distingue un succès vide (fin réelle du catalogue) d'un échec réseau/HTTP/décodage.
public enum CatalogPageOutcome: Sendable {
    /// Réponse valide, y compris un tableau vide = fin réelle de pagination.
    case success([StremioMeta])
    /// Échec — ne doit jamais être pris pour une fin de pagination ni un succès vide.
    case failure(AddonFailure)

    public var metas: [StremioMeta] {
        if case .success(let metas) = self { return metas }
        return []
    }

    public var failure: AddonFailure? {
        if case .failure(let failure) = self { return failure }
        return nil
    }

    public var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}

/// Issue agrégée d'une recherche multi-addons.
/// Conserve les résultats des addons qui répondent et les erreurs de ceux qui échouent.
public struct CatalogSearchOutcome: Sendable {
    /// Résultats fusionnés (dédoublonnés, ordre addon stable) des addons ayant répondu.
    public var metas: [StremioMeta]
    /// Échecs des addons interrogés (une annulation y figure avec `kind == .cancelled`).
    public var failures: [AddonFailure]
    /// Nombre de couplages addon/catalogue interrogés.
    public var queriedCount: Int
    /// Nombre ayant répondu valablement (succès, même vide).
    public var succeededCount: Int

    public init(metas: [StremioMeta], failures: [AddonFailure], queriedCount: Int, succeededCount: Int) {
        self.metas = metas
        self.failures = failures
        self.queriedCount = queriedCount
        self.succeededCount = succeededCount
    }

    /// Aucun addon compatible / aucune requête pertinente.
    public var hasNoSource: Bool { queriedCount == 0 }
    /// Tous les addons interrogés ont échoué.
    public var isTotalFailure: Bool { queriedCount > 0 && succeededCount == 0 }
    /// Certains ont répondu, d'autres ont échoué — ne jamais transformer en échec total.
    public var isPartial: Bool { succeededCount > 0 && !failures.isEmpty }
    /// Tous ont répondu, aucun résultat, aucun échec : vide réel.
    public var isEmptySuccess: Bool { succeededCount > 0 && failures.isEmpty && metas.isEmpty }
    /// Échecs affichables (exclut les annulations).
    public var displayableFailures: [AddonFailure] { failures.filter { !$0.isCancellation } }
}

// MARK: - Streams

/// Événement du chargement progressif des versions d'un contenu.
/// Permet de savoir quel addon a répondu, lequel a échoué, lequel a répondu vide,
/// et quand tous les addons ont terminé. Une annulation termine le flux sans `.finished`.
public enum StreamEvent: Sendable {
    /// Une version reçue (chargement progressif conservé).
    case option(StreamOption)
    /// Un addon a répondu valablement sans aucune version.
    case addonEmpty(addonID: String, addonName: String)
    /// Un addon a échoué (réseau, HTTP, décodage) — détail redacted.
    case addonFailed(AddonFailure)
    /// Tous les addons interrogés ont terminé. Absent si l'opération a été annulée.
    case finished
}

// MARK: - Sous-titres

/// Issue agrégée du chargement des sous-titres multi-addons.
/// Distingue aucun sous-titre (succès vide) d'une erreur réseau/HTTP/décodage.
/// Une erreur de sous-titres ne doit jamais empêcher la lecture.
public struct SubtitleOutcome: Sendable {
    /// Sous-titres collectés (dédoublonnés par URL, HTTP uniquement) des addons ayant répondu.
    public var subtitles: [StremioSubtitle]
    /// Échecs des addons interrogés.
    public var failures: [AddonFailure]
    /// Nombre d'addons interrogés.
    public var queriedCount: Int
    /// Nombre ayant répondu valablement (succès, même vide).
    public var succeededCount: Int

    public init(subtitles: [StremioSubtitle], failures: [AddonFailure], queriedCount: Int, succeededCount: Int) {
        self.subtitles = subtitles
        self.failures = failures
        self.queriedCount = queriedCount
        self.succeededCount = succeededCount
    }

    public var hasNoSource: Bool { queriedCount == 0 }
    public var isTotalFailure: Bool { queriedCount > 0 && succeededCount == 0 }
    public var isPartial: Bool { succeededCount > 0 && !failures.isEmpty }
    /// Aucun sous-titre disponible : tous ont répondu, aucun échec, liste vide.
    public var isEmptySuccess: Bool { succeededCount > 0 && failures.isEmpty && subtitles.isEmpty }
    public var displayableFailures: [AddonFailure] { failures.filter { !$0.isCancellation } }
}
