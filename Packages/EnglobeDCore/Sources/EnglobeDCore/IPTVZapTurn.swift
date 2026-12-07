import Foundation

/// Génération de zapping : une seule tâche vivante.
///
/// `slotOpened` n’est vrai qu’entre un `beginPlayback` réussi de ce commit et la fin
/// du commit. Une nouvelle pression annule la précédente et ne demande `endPlayback`
/// que dans ce cas — le debounce (flux courant encore ouvert) ne libère pas le créneau.
public struct IPTVZapTurn: Equatable, Sendable {
    public var generation: UInt64
    public var slotOpened: Bool

    public init(generation: UInt64 = 0, slotOpened: Bool = false) {
        self.generation = generation
        self.slotOpened = slotOpened
    }

    public var token: UInt64 { generation }

    public func isCurrent(_ token: UInt64) -> Bool {
        token == generation
    }

    /// Nouvelle cible. `endPlayback` si le commit annulé tenait déjà le créneau.
    public func press() -> (next: IPTVZapTurn, endPlayback: Bool) {
        let release = slotOpened
        return (IPTVZapTurn(generation: generation &+ 1, slotOpened: false), release)
    }

    /// Après un `beginPlayback` réussi, tant que `token` est toujours le dernier.
    public func markSlotOpened(token: UInt64) -> IPTVZapTurn? {
        guard isCurrent(token) else { return nil }
        return IPTVZapTurn(generation: generation, slotOpened: true)
    }

    /// Le lecteur a pris le relais : une pression suivante ne libère pas avant son propre commit.
    public func finishCommit(token: UInt64) -> IPTVZapTurn? {
        guard isCurrent(token) else { return nil }
        return IPTVZapTurn(generation: generation, slotOpened: false)
    }
}
