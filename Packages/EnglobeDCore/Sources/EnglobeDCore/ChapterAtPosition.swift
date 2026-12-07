import Foundation

/// Intervalle de chapitre (début seulement) pour une recherche pure.
public struct ChapterStart: Equatable, Sendable {
    public let title: String
    public let start: Double

    public init(title: String, start: Double) {
        self.title = title
        self.start = start
    }
}

/// Chapitre contenant une position de scrub — pure, testable.
public enum ChapterAtPosition: Sendable {
    /// Titre du chapitre dont `[start, nextStart)` contient `target`.
    /// `nil` si liste vide, ou si `target` est strictement avant le premier `start`.
    /// Les chapitres sont traités triés par `start` croissant (tri local, pas d’effet de bord).
    public static func title(chapters: [ChapterStart], at target: Double) -> String? {
        guard !chapters.isEmpty else { return nil }
        let sorted = chapters.sorted { $0.start < $1.start }
        guard target >= sorted[0].start else { return nil }
        var match: String?
        for chapter in sorted {
            if chapter.start <= target {
                match = chapter.title
            } else {
                break
            }
        }
        return match
    }
}
