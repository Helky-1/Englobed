import Foundation

/// Quelles étapes hors lecteur lancer au démarrage d’une lecture.
/// Pour une chaîne IPTV, tout reste à `false` (chemin de zap allégé).
public struct LiveStartupPlan: Equatable, Sendable {
    public var loadShowPicks: Bool
    public var loadEpisodeIDs: Bool
    public var loadStremioSubtitles: Bool
    public var checkAnime: Bool
    public var loadExtras: Bool

    public init(
        loadShowPicks: Bool,
        loadEpisodeIDs: Bool,
        loadStremioSubtitles: Bool,
        checkAnime: Bool,
        loadExtras: Bool
    ) {
        self.loadShowPicks = loadShowPicks
        self.loadEpisodeIDs = loadEpisodeIDs
        self.loadStremioSubtitles = loadStremioSubtitles
        self.checkAnime = checkAnime
        self.loadExtras = loadExtras
    }

    /// Plan de démarrage. Chaîne IPTV ou vidéo YouTube → tout désactivé ; sinon comportement historique.
    public static func make(
        isChannel: Bool,
        isTrailer: Bool,
        hasStremioAuth: Bool,
        animeUpscaling: Bool,
        isYouTubeVideo: Bool = false
    ) -> LiveStartupPlan {
        if isChannel || isYouTubeVideo {
            return LiveStartupPlan(
                loadShowPicks: false,
                loadEpisodeIDs: false,
                loadStremioSubtitles: false,
                checkAnime: false,
                loadExtras: false
            )
        }
        return LiveStartupPlan(
            loadShowPicks: true,
            loadEpisodeIDs: hasStremioAuth && !isTrailer,
            loadStremioSubtitles: hasStremioAuth && !isTrailer,
            checkAnime: animeUpscaling && !isTrailer,
            loadExtras: !isTrailer
        )
    }
}
