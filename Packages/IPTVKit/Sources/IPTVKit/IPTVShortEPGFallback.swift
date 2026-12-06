import Foundation

/// Décision pure : quels ids passent par le repli Xtream `get_short_epg`, et dans quel ordre.
/// Aucun réseau. Le plafond anti-ban est fixe (`maxChannels`).
public enum IPTVShortEPGFallback {
    /// Nombre maximum de `get_short_epg` par vague.
    public static let maxChannels = 12

    /// - Parameters:
    ///   - kind: M3U → aucun id (pas de `get_short_epg`).
    ///   - orderedIds: ordre du viewport. Les ids choisis le conservent.
    ///   - coveredIds: déjà couverts (cache suffisant ou index) — exclus, sans consommer le plafond.
    ///   - circuitOpen: coupe-circuit provider ouvert → aucun id.
    public static func channelIds(
        kind: IPTVSourceKind,
        orderedIds: [String],
        coveredIds: Set<String>,
        circuitOpen: Bool
    ) -> [String] {
        guard kind == .xtream, !circuitOpen else { return [] }
        var chosen: [String] = []
        chosen.reserveCapacity(min(maxChannels, orderedIds.count))
        var seen = Set<String>()
        seen.reserveCapacity(min(maxChannels, orderedIds.count))
        for id in orderedIds {
            if chosen.count == maxChannels { break }
            if coveredIds.contains(id) { continue }
            if !seen.insert(id).inserted { continue }
            chosen.append(id)
        }
        return chosen
    }
}
