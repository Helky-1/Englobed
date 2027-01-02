import Foundation

/// Fusion de listes « reprendre la lecture » (films, séries, vidéos YouTube…),
/// de la plus récente à la plus ancienne. Pure : ids et dates fournis par l'appelant.
public enum ContinueWatchingMerge: Sendable {
    /// Fusionne plusieurs listes en une seule, du plus récemment lu au plus ancien.
    ///
    /// - Doublons : un élément est écarté si l'une de ses clés a déjà été vue ;
    ///   la première occurrence (dans l'ordre des listes) gagne.
    /// - Sans date : en fin de liste ; à date égale, l'ordre d'arrivée est conservé (tri stable).
    public static func merged<Element>(
        _ lists: [[Element]],
        keys: (Element) -> [String],
        date: (Element) -> Date?
    ) -> [Element] {
        var seen = Set<String>()
        var kept: [(element: Element, offset: Int)] = []
        var offset = 0
        for list in lists {
            for element in list {
                defer { offset += 1 }
                let elementKeys = keys(element)
                guard !elementKeys.contains(where: seen.contains) else { continue }
                seen.formUnion(elementKeys)
                kept.append((element, offset))
            }
        }
        return kept
            .sorted { a, b in
                let x = date(a.element) ?? .distantPast
                let y = date(b.element) ?? .distantPast
                return x != y ? x > y : a.offset < b.offset
            }
            .map(\.element)
    }
}
