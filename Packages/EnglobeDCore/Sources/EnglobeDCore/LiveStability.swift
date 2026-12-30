import Foundation

/// Profil de stabilité du direct IPTV. `balanced` ne touche pas au moteur.
public enum LiveStabilityProfile: String, Sendable, Equatable, CaseIterable {
    case fast
    case balanced
    case stable

    /// Bornes relevées dans AetherEngine 7.87.0 (checkout du tag, inchangées depuis 7.85.0).
    ///
    /// `LoadOptions.liveJoinProfile` : `LiveJoinProfile`, défaut `.fastZap`.
    /// - `.fastZap` : cible de coupe `0,5` s (`HLSVideoEngine.fastZapLiveCutTargetSeconds`).
    /// - `.standard` : cible de coupe `4` s (`targetSegmentDuration`), holdback ≥ `18` s
    ///   (`3 × TARGETDURATION` avec TARGETDURATION ≥ 6). Exemple documenté : `30` s sur un GOP de 10 s.
    ///
    /// `LoadOptions.liveEdgeCushionSeconds` : `Double?`, unité secondes, défaut `nil`
    /// (distance propre au chemin). Positif et fini, plafonné à
    /// `LiveEdgePolicy.maximumEdgeCushionSeconds` = `45`. Une valeur non positive vaut `nil`.
    /// Le coussin ne rapproche jamais la tête de lecture du direct.
    public enum EngineBounds {
        public static let fastZapCutSeconds = 0.5
        public static let standardCutSeconds = 4.0
        public static let standardHoldbackFloorSeconds = 18.0
        public static let standardHoldbackDeepSeconds = 30.0
        public static let maximumEdgeCushionSeconds = 45.0
    }

    /// `nil` = laisser la valeur par défaut du moteur.
    public static func engineValues(for profile: Self) -> LiveEngineValues {
        switch profile {
        case .balanced:
            return LiveEngineValues(joinProfile: nil, edgeCushionSeconds: nil)
        case .fast:
            // Plus près autorisé : `.fastZap` (déjà le défaut) et aucun coussin.
            return LiveEngineValues(joinProfile: .fastZap, edgeCushionSeconds: nil)
        case .stable:
            // Plus loin : `.standard` + coussin de 30 s (exemple documenté, dans ]0, 45]).
            return LiveEngineValues(
                joinProfile: .standard,
                edgeCushionSeconds: EngineBounds.standardHoldbackDeepSeconds
            )
        }
    }

    /// Score monotone en secondes (coupe documentée + coussin, `nil` = 0).
    /// Défaut moteur = coupe fastZap 0,5 s et coussin 0. Un coussin ne peut pas descendre sous ça.
    public static func latencyScore(_ values: LiveEngineValues) -> Double {
        let cut: Double
        switch values.joinProfile {
        case .standard:
            cut = EngineBounds.standardCutSeconds
        case .fastZap, nil:
            cut = EngineBounds.fastZapCutSeconds
        }
        return cut + (values.edgeCushionSeconds ?? 0)
    }
}

/// Choix de `LiveJoinProfile` sans dépendre d’AetherEngine.
public enum LiveJoinChoice: String, Sendable, Equatable {
    /// `LiveJoinProfile.fastZap`
    case fastZap
    /// `LiveJoinProfile.standard`
    case standard
}

public struct LiveEngineValues: Equatable, Sendable {
    /// `nil` : ne pas assigner `liveJoinProfile`.
    public var joinProfile: LiveJoinChoice?
    /// `nil` : ne pas assigner `liveEdgeCushionSeconds`.
    public var edgeCushionSeconds: Double?

    public init(joinProfile: LiveJoinChoice?, edgeCushionSeconds: Double?) {
        self.joinProfile = joinProfile
        self.edgeCushionSeconds = edgeCushionSeconds
    }
}
