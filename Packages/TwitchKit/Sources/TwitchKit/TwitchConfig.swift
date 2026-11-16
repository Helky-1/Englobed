import Foundation

/// Configuration Twitch (Client ID via Info.plist / env — jamais hardcodé en repo).
public struct TwitchConfig: Sendable {
    public var clientID: String
    public var clientSecret: String?
    public var helixBaseURL: URL
    public var idBaseURL: URL

    public init(
        clientID: String,
        clientSecret: String? = nil,
        helixBaseURL: URL = URL(string: "https://api.twitch.tv")!,
        idBaseURL: URL = URL(string: "https://id.twitch.tv")!
    ) {
        self.clientID = clientID
        self.clientSecret = Self.sanitize(clientSecret)
        self.helixBaseURL = helixBaseURL
        self.idBaseURL = idBaseURL
    }

    public static var `default`: TwitchConfig { resolved() }

    public static func resolved(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> TwitchConfig {
        let plistID = bundle.object(forInfoDictionaryKey: "TwitchClientID") as? String
        let clientID = sanitize(plistID)
            ?? sanitize(environment["TWITCH_CLIENT_ID"])
            ?? "YOUR_TWITCH_CLIENT_ID"
        return TwitchConfig(clientID: clientID)
    }

    public static let defaultScopes = "user:read:follows"

    /// Client-ID public du site Twitch (GQL / player) — pas un secret.
    public static let gqlPlaybackClientID = "kimne78kx3ncx6brgo4mv6wki5h1ko"

    public static let gqlUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    public var isConfigured: Bool {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "YOUR_TWITCH_CLIENT_ID" && !trimmed.contains("$(")
    }

    private static func sanitize(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.contains("$(")
        else { return nil }
        return trimmed
    }
}
