import Foundation

/// Résolution pure d'un lien Top Shelf qui vise un épisode (`type: episode`).
/// L'id reçu est l'identifiant complet de l'épisode (`série:saison:épisode`).
public enum EpisodeDeepLink: Sendable {
    /// Action à mener une fois la série chargée.
    public enum Action: Equatable, Sendable {
        /// Lire l'épisode trouvé, à sa position de reprise.
        case playEpisode
        /// Épisode introuvable, ou lien « item » : ouvrir la fiche de la série.
        case openSeries
    }

    /// Les ids d'un lien épisode : la série à charger et l'épisode exact à retrouver.
    public struct Target: Equatable, Sendable {
        public let seriesID: String
        public let episodeID: String

        public init(seriesID: String, episodeID: String) {
            self.seriesID = seriesID
            self.episodeID = episodeID
        }
    }

    /// Découpe l'id reçu en (série, épisode) ; nil si ce n'est pas un id d'épisode
    /// `…:saison:épisode` (les deux derniers segments numériques) — lien à traiter comme avant.
    public static func target(episodeID id: String) -> Target? {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3,
              Int(parts[parts.count - 1]) != nil,
              Int(parts[parts.count - 2]) != nil
        else { return nil }
        let seriesID = parts.dropLast(2).joined(separator: ":")
        guard !seriesID.isEmpty else { return nil }
        return Target(seriesID: seriesID, episodeID: id)
    }

    /// L'index de l'épisode dont l'un des ids est exactement l'id reçu ; nil s'il est introuvable.
    public static func episodeIndex<Element>(
        in episodes: [Element],
        receivedID: String,
        ids: (Element) -> [String]
    ) -> Int? {
        episodes.firstIndex { ids($0).contains(receivedID) }
    }

    /// L'action décidée pour un lien résolu.
    public static func action(shouldPlay: Bool, episodeFound: Bool) -> Action {
        shouldPlay && episodeFound ? .playEpisode : .openSeries
    }
}
