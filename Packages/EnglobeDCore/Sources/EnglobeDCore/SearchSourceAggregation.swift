import Foundation

/// Agrégation pure de résultats de recherche multi-sources, publiée source par source.
///
/// - L'ordre d'affichage (`sources`) est fixe et ne dépend pas de l'ordre d'arrivée.
/// - `beginQuery(token:)` ouvre une requête : chaque source garde ses anciens
///   éléments (SWR pendant la frappe) et redevient « en attente ».
/// - `respond(source:token:items:)` ne prend effet que pour la requête courante :
///   une réponse périmée est ignorée. Une source qui répond remplace ses anciens
///   éléments, y compris par une liste vide (échec ou aucun résultat).
/// - `isComplete` : toutes les sources ont répondu pour la requête courante.
public struct SearchSourceAggregation<Source: Hashable, Element> {
    public private(set) var sources: [Source]
    public private(set) var queryToken: Int
    public private(set) var queryInFlight: Bool
    private var itemsBySource: [Source: [Element]]
    private var respondedSources: Set<Source>

    public init(sources: [Source], queryToken: Int = 0) {
        self.sources = sources
        self.queryToken = queryToken
        self.queryInFlight = false
        self.itemsBySource = [:]
        self.respondedSources = []
    }

    /// Éléments d'une source : les anciens tant qu'elle n'a pas répondu.
    public func items(for source: Source) -> [Element] {
        itemsBySource[source] ?? []
    }

    /// Tous les éléments, dans l'ordre d'affichage fixe des sources.
    public var mergedItems: [Element] {
        sources.flatMap { itemsBySource[$0] ?? [] }
    }

    public var isEmpty: Bool { mergedItems.isEmpty }

    /// Toutes les sources ont répondu pour la requête courante.
    public var isComplete: Bool {
        !sources.isEmpty && respondedSources.count == sources.count
    }

    /// Ouvre une nouvelle requête : nouveau token, anciennes listes conservées,
    /// toutes les sources redeviennent « en attente ».
    public mutating func beginQuery(token: Int) {
        queryToken = token
        respondedSources = []
        queryInFlight = true
    }

    /// Réponse d'une source. Retourne false si la réponse est périmée
    /// (autre token, source inconnue ou aucune requête en cours).
    @discardableResult
    public mutating func respond(source: Source, token: Int, items: [Element]) -> Bool {
        guard queryInFlight, token == queryToken, sources.contains(source) else { return false }
        itemsBySource[source] = items
        respondedSources.insert(source)
        if respondedSources.count == sources.count {
            queryInFlight = false
        }
        return true
    }

    /// Réinitialise tout (requête annulée, moins de 2 caractères).
    public mutating func reset(token: Int) {
        queryToken = token
        itemsBySource = [:]
        respondedSources = []
        queryInFlight = false
    }
}
