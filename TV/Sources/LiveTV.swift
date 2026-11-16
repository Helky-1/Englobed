import SwiftUI

/// Chaînes récemment jouées sur cet Apple TV (réutilisé quand la grille IPTV arrivera).
enum RecentChannels {
    private static let key = "live.recent"
    private static let limit = 30

    static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func note(_ id: String) {
        UserDefaults.standard.set(Array(([id] + ids.filter { $0 != id }).prefix(limit)), forKey: key)
    }
}

/// Logo de chaîne (image Primary Jellyfin / URL absolue), sinon numéro ou initiales.
struct ChannelLogo: View {
    @EnvironmentObject private var session: Session
    let channel: Item

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous).fill(Theme.gray800)
            if let url = logoURL {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFit().padding(Theme.px(6))
                    } else if case .failure = phase {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
    }

    private var logoURL: URL? {
        if let absolute = ArtURL.poster(channel, client: session.client, height: 180) { return absolute }
        guard let tag = channel.tag("Primary"), let client = session.client else { return nil }
        return client.image(channel.id, .primary, tag: tag, width: 240)
    }

    private var fallback: some View {
        Text(channel.channelNumber ?? String((channel.name ?? "?").prefix(2)))
            .font(Theme.font(Theme.base, .semibold))
            .foregroundStyle(Theme.gray300)
    }
}
