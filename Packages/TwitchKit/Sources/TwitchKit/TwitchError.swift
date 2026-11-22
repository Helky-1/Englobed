import Foundation

public enum TwitchError: Error, LocalizedError, Sendable, Equatable {
    case notConfigured
    case unauthorized
    case notFound
    case decoding
    case expired
    case cancelled
    case rateLimited(retryAfter: Double?)
    case httpStatus(Int)
    case proxyUnavailable
    /// Proxies joignables, mais tous renvoient un master qui passe par le CDN Twitch (pubs).
    case proxyPassthrough
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "Twitch Client ID is not configured."
        case .unauthorized: return "Twitch session expired. Reconnect your account."
        case .notFound: return "Twitch resource not found."
        case .decoding: return "Could not decode Twitch response."
        case .expired: return "Twitch login code expired."
        case .cancelled: return "Cancelled."
        case .rateLimited: return "Twitch rate limit reached. Try again shortly."
        case .httpStatus(let code): return "Twitch HTTP \(code)."
        case .proxyUnavailable: return "No ad-free playlist proxy responded."
        case .proxyPassthrough: return "Playlist proxies only returned Twitch CDN streams (ads)."
        case .message(let text): return text
        }
    }
}

public extension Notification.Name {
    static let twitchNeedsReauthentication = Notification.Name("englobed.twitchNeedsReauthentication")
    static let twitchAccessTokenDidRefresh = Notification.Name("englobed.twitchAccessTokenDidRefresh")
    /// Shell : page Twitch redevient visible (rail / retour foreground).
    static let twitchBrowseBecameVisible = Notification.Name("englobed.twitchBrowseBecameVisible")
}
