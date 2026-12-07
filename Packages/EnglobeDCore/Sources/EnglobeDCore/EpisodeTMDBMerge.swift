import Foundation

/// Champs d’épisode exposés à la fusion TMDB (ids stables, sans modèle UI).
public struct EpisodeDisplayFields: Equatable, Sendable {
    public var id: String
    public var name: String?
    public var overview: String?
    public var stillURL: String?
    public var runtimeMinutes: Int?

    public init(
        id: String,
        name: String? = nil,
        overview: String? = nil,
        stillURL: String? = nil,
        runtimeMinutes: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.overview = overview
        self.stillURL = stillURL
        self.runtimeMinutes = runtimeMinutes
    }
}

/// Fusion pure TMDB → champs d’épisode : ids conservés, vides non écrasés.
public enum EpisodeTMDBMerge: Sendable {
    /// Applique les champs TMDB non vides. `nil` si le résultat est identique à `base`
    /// (aucune écriture UI nécessaire).
    public static func apply(
        base: EpisodeDisplayFields,
        tmdbName: String?,
        tmdbOverview: String?,
        tmdbStillURL: String?,
        tmdbRuntimeMinutes: Int?,
        seriesPosterURL: String?
    ) -> EpisodeDisplayFields? {
        var out = base
        if let name = tmdbName, !name.isEmpty {
            out.name = name
        }
        if let overview = tmdbOverview, !overview.isEmpty {
            out.overview = overview
        }
        let runtimeMissing = out.runtimeMinutes == nil || out.runtimeMinutes == 0
        if runtimeMissing, let minutes = tmdbRuntimeMinutes, minutes > 0 {
            out.runtimeMinutes = minutes
        }
        let stillMissing = out.stillURL == nil
            || out.stillURL?.isEmpty == true
            || out.stillURL == seriesPosterURL
        if stillMissing, let still = tmdbStillURL, !still.isEmpty {
            out.stillURL = still
        }
        return out == base ? nil : out
    }
}
