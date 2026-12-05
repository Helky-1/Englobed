import Foundation

/// Réglages de coût UI. Le profil « tout faux » reproduit le comportement actuel.
public struct PerformanceProfile: Equatable, Sendable {
    public var washBlur: Bool
    public var heroAutoAdvance: Bool
    /// Autorise les aperçus (le réglage utilisateur reste en plus).
    public var cardPreviews: Bool
    /// Autorise les bandes-annonces dans l’aperçu.
    public var cardTrailers: Bool
    public var staggerMax: Int
    public var crossfadeSeconds: Double
    public var imageMaxPixel: Double
    /// Nombre de fournisseurs EPG lancés ensemble. `epgPrefetchUnbounded` = pas de plafond en plus.
    public var epgPrefetchConcurrency: Int

    /// Stagger actuel (`Motion.staggerMax`).
    public static let currentStaggerMax = 8
    /// Fondu hero actuel (`Motion.hero`, 0,25 s).
    public static let currentCrossfadeSeconds = 0.25
    /// Fondu court actuel (`Motion.fast`, 0,15 s).
    public static let fastCrossfadeSeconds = 0.15
    /// Plafond decode images — aligné sur `ImageFetchPolicy.pixelTiers` (max 512).
    public static let currentImageMaxPixel = 512.0
    /// Allégé : palier inférieur (256) pour réduire la mémoire GPU.
    public static let lightImageMaxPixel = 256.0
    /// Prefetch actuel : un groupe pour tous les fournisseurs (gate interne déjà à 1).
    public static let epgPrefetchUnbounded = Int.max
    /// Allégé : un fournisseur à la fois. Plancher du gate (`max(1, …)`).
    public static let epgPrefetchLight = 1

    public static func make(light: Bool, thermalSerious: Bool, reduceMotion: Bool) -> PerformanceProfile {
        let calm = light || reduceMotion
        let holdPreviews = light || thermalSerious
        return PerformanceProfile(
            washBlur: !light,
            heroAutoAdvance: !light && !reduceMotion,
            cardPreviews: !holdPreviews,
            cardTrailers: !holdPreviews,
            staggerMax: calm ? 0 : currentStaggerMax,
            crossfadeSeconds: calm ? fastCrossfadeSeconds : currentCrossfadeSeconds,
            imageMaxPixel: light ? lightImageMaxPixel : currentImageMaxPixel,
            epgPrefetchConcurrency: light ? epgPrefetchLight : epgPrefetchUnbounded
        )
    }
}
