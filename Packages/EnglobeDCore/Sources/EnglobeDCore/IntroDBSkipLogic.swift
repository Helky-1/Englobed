import Foundation

/// Logique pure d’affichage / consommation du bouton skip.
public enum IntroDBSkipLogic {
    public static let offerTimeoutSeconds: Double = 10

    /// Segment actif pour le bouton : `start <= position < end - 1`, non consommé.
    public static func visibleSegment(
        position: Double,
        segments: [IntroDBSegment],
        consumed: Set<String>
    ) -> IntroDBSegment? {
        segments.first { seg in
            !consumed.contains(seg.id)
                && position >= seg.start
                && position < seg.end - 1
        }
    }

    /// Après seek arrière avant `start`, le segment peut réapparaître.
    public static func reclaimConsumed(
        position: Double,
        segments: [IntroDBSegment],
        consumed: Set<String>
    ) -> Set<String> {
        var next = consumed
        for seg in segments where next.contains(seg.id) && position < seg.start {
            next.remove(seg.id)
        }
        return next
    }

    /// Seek cible bornée : jamais au-delà de `duration - 1`.
    public static func seekTarget(end: Double, duration: Double) -> Double {
        guard duration > 0 else { return max(end, 0) }
        return min(end, max(duration - 1, 0))
    }

    /// Outro/Preview qui touche la fin (comportement fin d’épisode).
    public static func endsEpisode(_ segment: IntroDBSegment, duration: Double) -> Bool {
        duration > 0 && segment.end >= duration * 0.9 && duration - segment.end <= 30
    }
}
