import Foundation

/// Fenêtre d’ids UI pour catalogues massifs — évite `ForEach` / Focus / `Equatable`
/// sur l’intégralité de `orderedIds` (ex. catégorie « All » à 10–20k chaînes).
///
/// Indices **absolus** dans la liste catégorie (prefetch EPG / logos inchangés).
/// Sous `softCap`, la fenêtre couvre tout (comportement historique).
/// Au-delà : fenêtre glissante plafonnée à `maximumCount` (page SQLite).
public struct LiveTVChannelUIWindow: Equatable, Sendable {
    /// Aligné zap store : au-delà, fenêtrage UI.
    public static let softCap = 400
    /// ~24 rangées × 4 colonnes grille.
    public static let initialCount = 96
    public static let expandChunk = 64
    /// Plafond fenêtre active — aligné `IPTVIndexedCatalogStore.maximumPageChannels`.
    public static let maximumCount = 200

    /// Borne basse inclusive.
    public var lowerBound: Int
    /// Borne haute exclusive.
    public var upperBound: Int
    public var totalCount: Int

    public init(lowerBound: Int, upperBound: Int, totalCount: Int) {
        self.totalCount = max(0, totalCount)
        let hi = min(max(0, upperBound), self.totalCount)
        let lo = min(max(0, lowerBound), hi)
        self.lowerBound = lo
        self.upperBound = hi
    }

    public var coversAll: Bool {
        lowerBound == 0 && upperBound == totalCount
    }

    public var count: Int { upperBound - lowerBound }

    /// Fenêtre initiale centrée sur `preferredIndex` si le total dépasse `softCap`.
    public static func make(totalCount: Int, preferredIndex: Int?) -> LiveTVChannelUIWindow {
        let total = max(0, totalCount)
        guard total > softCap else {
            return LiveTVChannelUIWindow(lowerBound: 0, upperBound: total, totalCount: total)
        }
        let preferred: Int
        if let preferredIndex {
            preferred = min(max(0, preferredIndex), total - 1)
        } else {
            preferred = 0
        }
        let span = min(initialCount, maximumCount, total)
        let half = span / 2
        var lo = max(0, preferred - half)
        var hi = min(total, lo + span)
        if hi - lo < span {
            lo = max(0, hi - span)
        }
        return LiveTVChannelUIWindow(lowerBound: lo, upperBound: hi, totalCount: total)
    }

    /// Glisse / étend la fenêtre pour garder `index` visible (plafond `maximumCount`).
    /// - Returns: `true` si les bornes ont changé.
    @discardableResult
    public mutating func ensureVisible(index: Int) -> Bool {
        guard totalCount > 0 else { return false }
        let clamped = min(max(0, index), totalCount - 1)
        if coversAll { return false }

        let before = (lowerBound, upperBound)
        let margin = Self.expandChunk
        let maxSpan = min(Self.maximumCount, totalCount)
        let minSpan = min(Self.initialCount, maxSpan)

        if clamped < lowerBound + margin {
            lowerBound = max(0, clamped - margin)
        }
        if clamped >= upperBound - margin {
            upperBound = min(totalCount, clamped + margin + 1)
        }
        if upperBound - lowerBound < minSpan {
            let need = minSpan - (upperBound - lowerBound)
            lowerBound = max(0, lowerBound - need)
            upperBound = min(totalCount, upperBound + need)
        }
        // Plafond page : glisser plutôt que grossir sans borne.
        if upperBound - lowerBound > maxSpan {
            if clamped - lowerBound <= upperBound - 1 - clamped {
                upperBound = min(totalCount, lowerBound + maxSpan)
            } else {
                lowerBound = max(0, upperBound - maxSpan)
            }
            if clamped < lowerBound {
                lowerBound = max(0, clamped - margin)
                upperBound = min(totalCount, lowerBound + maxSpan)
            } else if clamped >= upperBound {
                upperBound = min(totalCount, clamped + margin + 1)
                lowerBound = max(0, upperBound - maxSpan)
            }
        }
        return before != (lowerBound, upperBound)
    }

    /// Slice absolue — vide si hors bornes.
    public func slice(from ids: [String]) -> [String] {
        guard !ids.isEmpty, lowerBound < upperBound else { return [] }
        let lo = min(lowerBound, ids.count)
        let hi = min(upperBound, ids.count)
        guard lo < hi else { return [] }
        return Array(ids[lo..<hi])
    }

    /// Index id → position absolue (page déjà bornée à la fenêtre).
    public func absoluteIndexById(fromPage page: [String]) -> [String: Int] {
        var map = [String: Int](minimumCapacity: page.count)
        for (offset, id) in page.enumerated() {
            map[id] = lowerBound + offset
        }
        return map
    }

    /// Index id → position absolue dans la catégorie (uniquement pour la slice courante).
    public func absoluteIndexById(from ids: [String]) -> [String: Int] {
        absoluteIndexById(fromPage: slice(from: ids))
    }
}
