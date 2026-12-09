import IPTVKit
import SwiftUI

/// Données stables d’une tuile Live (hors EPG) — évite un lookup store dans chaque body de tuile.
struct ChannelNowTileSnapshot: Equatable {
    let id: String
    let name: String
    let item: Item
    let badge: String?

    @MainActor
    static func make(channelId: String) -> ChannelNowTileSnapshot {
        if let channel = IPTVStore.shared.channel(id: channelId) {
            return ChannelNowTileSnapshot(
                id: channelId,
                name: channel.name,
                item: channel.asItem(),
                badge: IPTVStore.shared.providerBadge(for: channelId)
            )
        }
        return ChannelNowTileSnapshot(
            id: channelId,
            name: "",
            item: Item(id: channelId, name: "", type: "TvChannel"),
            badge: nil
        )
    }
}
