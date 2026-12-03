import Foundation
import TwitchKit

enum TwitchItemID {
    static let streamPrefix = "twitch:login:"
    static let gamePrefix = "twitch:game:"

    static func stream(login: String) -> String { streamPrefix + login.lowercased() }
    static func game(id: String) -> String { gamePrefix + id }

    static func login(from itemID: String) -> String? {
        guard itemID.hasPrefix(streamPrefix) else { return nil }
        let login = String(itemID.dropFirst(streamPrefix.count))
        return login.isEmpty ? nil : login
    }

    static func gameID(from itemID: String) -> String? {
        guard itemID.hasPrefix(gamePrefix) else { return nil }
        let id = String(itemID.dropFirst(gamePrefix.count))
        return id.isEmpty ? nil : id
    }
}

extension MediaItem {
    var isTwitchStream: Bool { id.hasPrefix(TwitchItemID.streamPrefix) }
    var isTwitchGame: Bool { id.hasPrefix(TwitchItemID.gamePrefix) }
    var isTwitch: Bool { isTwitchStream || isTwitchGame }
    var twitchLogin: String? { TwitchItemID.login(from: id) }
}

enum TwitchItemBridge {
    /// Dernière erreur de démarrage lecture (comme `IPTVStore.lastPlayError`).
    private(set) static var lastPlayError: String?

    static func streamItem(_ stream: TwitchStreamDTO) -> MediaItem {
        var item = MediaItem(
            id: TwitchItemID.stream(login: stream.userLogin),
            name: stream.title,
            type: MediaKind.twitchStream.rawValue
        )
        item.seriesName = stream.userName
        item.overview = [stream.gameName, viewersLabel(stream.viewerCount)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        // Preview CDN stable → bust à chaque rebuild (Helix reload ~60s) pour rafraîchir le frame.
        let bust = "\(stream.id)-\(Int(Date().timeIntervalSince1970))"
        if let thumb = stream.thumbnail(width: 640, height: 360, cacheBust: bust)?.absoluteString {
            item.imageTags = ["primary": thumb]
            item.backdropImageTags = [thumb]
        }
        item.channelNumber = stream.viewerCount.map(String.init)
        item.locationType = "File"
        return item
    }

    static func gameItem(_ game: TwitchGameDTO) -> MediaItem {
        var item = MediaItem(
            id: TwitchItemID.game(id: game.id),
            name: game.name,
            type: MediaKind.twitchGame.rawValue
        )
        if let art = game.boxArt(width: 285, height: 380)?.absoluteString {
            item.imageTags = ["primary": art]
        }
        item.locationType = "File"
        return item
    }

    static func makePlayRequest(for item: MediaItem) async -> PlayRequest? {
        lastPlayError = nil
        guard let login = item.twitchLogin else {
            lastPlayError = L("Ce live Twitch n’a pas pu démarrer.")
            return nil
        }
        do {
            let adProtection = Self.adProtectionMode()
            let offer = try await TwitchService.shared.resolvePlayback(
                login: login,
                adProtection: adProtection
            )
            let preference = TwitchQualityPreference.load()
            let picked = preference.pick(from: offer)
            var source = MediaSource(
                id: item.id,
                name: item.seriesName ?? item.name ?? login,
                path: picked.url.absoluteString,
                requiredHttpHeaders: offer.httpHeaders,
                mediaStreams: nil,
                extra: nil
            )
            source.isInfiniteStream = true
            var request = PlayRequest(item: item, source: source, playSessionId: nil, startMs: nil)
            request.twitchMasterURL = offer.masterURL
            request.twitchQualities = offer.menuQualities
            request.twitchQualityID = picked.qualityID
            let mayContainAds = adProtection.monitorsAds && offer.mayContainAds
            request.twitchMayContainAds = mayContainAds
            request.twitchVodDelaySeconds = adProtection.prefersVodDelay
                ? offer.vodDelayOffsetSeconds
                : nil
            if mayContainAds {
                // Auto lit le master ; le moniteur a besoin d’une variante media concrète.
                if picked.qualityID == TwitchStreamQuality.auto.id {
                    request.twitchAdMonitorURL = offer.bestVideoQuality?.playlistURL
                } else {
                    request.twitchAdMonitorURL = picked.url
                }
            }
            return request
        } catch let error as TwitchError {
            lastPlayError = userFacingMessage(for: error)
            return nil
        } catch {
            lastPlayError = L("Ce live Twitch n’a pas pu démarrer.")
            return nil
        }
    }

    /// Aligné sur `Preferences.twitchAdProtection` (`twitch.adProtection`).
    private static func adProtectionMode() -> TwitchAdProtectionMode {
        let raw = UserDefaults.standard.string(forKey: "twitch.adProtection") ?? "delay"
        return TwitchAdProtectionMode(rawValue: raw) ?? .delay
    }

    private static func userFacingMessage(for error: TwitchError) -> String {
        switch error {
        case .notFound:
            return L("Cette chaîne Twitch n’est pas en direct.")
        case .proxyPassthrough, .proxyUnavailable:
            // Normalement rattrapé par le fallback Usher ; message si Usher échoue aussi.
            return L("Impossible d’ouvrir ce live Twitch pour le moment.")
        case .unauthorized, .expired:
            return L("Session Twitch expirée. Reconnecte ton compte.")
        case .notConfigured:
            return L("Twitch n’est pas configuré sur cette Apple TV.")
        case .rateLimited:
            return L("Trop de requêtes Twitch. Réessaie dans un instant.")
        case .cancelled:
            return L("Annulé.")
        case .decoding, .httpStatus, .message:
            return L("Ce live Twitch n’a pas pu démarrer.")
        }
    }

    private static func viewersLabel(_ count: Int?) -> String? {
        guard let count else { return nil }
        return "\(compactViewersLabel(count)) viewers"
    }

    /// Compteur compact pour les badges des rangées (ex. `12.3K`).
    static func compactViewersLabel(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        }
        if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        }
        return "\(count)"
    }
}
