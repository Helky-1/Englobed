import IPTVKit
import SwiftUI

/// Données stables d’une tuile Live (hors EPG) — évite un lookup store dans chaque body de tuile.
/// Le nom affiché et la qualité sont calculés **une fois** ici (regex statiques d’IPTVKit),
/// pas à chaque rendu ; le nom brut reste utilisé pour la teinte, la recherche et l’EPG.
struct ChannelNowTileSnapshot: Equatable {
    let id: String
    /// Nom brut de la playlist (jointure EPG, tri, recherche, teinte du logo).
    let name: String
    /// Nom affiché : nom brut de la playlist, intact (jamais tronqué à l’affichage).
    let displayName: String
    /// Qualité déduite des jetons du nom — `nil` = pas de badge, jamais devinée.
    let quality: IPTVChannelDisplayQuality?
    let item: Item
    /// Nom du fournisseur quand plusieurs fournisseurs sont actifs.
    let badge: String?

    @MainActor
    static func make(channelId: String) -> ChannelNowTileSnapshot {
        if let channel = IPTVStore.shared.channel(id: channelId) {
            let display = IPTVChannelDisplayName.make(raw: channel.name)
            return ChannelNowTileSnapshot(
                id: channelId,
                name: channel.name,
                displayName: display.name,
                quality: display.quality,
                item: channel.asItem(),
                badge: IPTVStore.shared.providerBadge(for: channelId)
            )
        }
        return ChannelNowTileSnapshot(
            id: channelId,
            name: "",
            displayName: "",
            quality: nil,
            item: Item(id: channelId, name: "", type: "TvChannel"),
            badge: nil
        )
    }
}
