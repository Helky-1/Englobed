import Foundation

/// Proxies playlist HLS community (pas Usher Twitch).
public enum TwitchProxyConfig {
    public static let lastValidProxyHostKey = "com.englobed.twitch.lastValidProxyHost"
    public static let customPlaylistProxyURLKey = "customPlaylistProxyURL"

    public static let livePlaylistBases: [String] = [
        "https://eu.luminous.dev/live",
        "https://eu2.luminous.dev/live",
        "https://eu3.luminous.dev/live",
        "https://as.luminous.dev/live",
        "https://twitch-al.nadeko.net/live",
        "https://lb-eu.cdn-perfprod.com/live",
        "https://lb-eu2.cdn-perfprod.com/live",
        "https://lb-eu3.cdn-perfprod.com/live",
        "https://lb-eu4.cdn-perfprod.com/live",
        "https://lb-eu5.cdn-perfprod.com/live",
        "https://lb-na.cdn-perfprod.com/live",
        "https://lb-as.cdn-perfprod.com/live",
        "https://lb-sa.cdn-perfprod.com/live",
    ]

    public static func livePlaylistURL(base: String, channel: String) -> URL? {
        let login = channel.lowercased()
        var comps = URLComponents(string: "\(base)/\(login)")
        comps?.queryItems = [
            URLQueryItem(name: "allow_source", value: "true"),
            URLQueryItem(name: "allow_audio_only", value: "true"),
        ]
        guard let url = comps?.url, isAllowedPlaylistMasterURL(url) else { return nil }
        return url
    }

    public static func expandCustomTemplate(_ template: String, channel: String) -> URL? {
        let login = channel.lowercased()
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let hasPlaceholder =
            trimmed.contains("$channel")
            || trimmed.contains("{channel}")
            || trimmed.contains("[channel]")
        let url: URL?
        if hasPlaceholder {
            let expanded = trimmed
                .replacingOccurrences(of: "$channel", with: login)
                .replacingOccurrences(of: "{channel}", with: login)
                .replacingOccurrences(of: "[channel]", with: login)
            url = URL(string: expanded)
        } else {
            let base = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            url = livePlaylistURL(base: base, channel: login)
        }
        guard let url, isAllowedPlaylistMasterURL(url) else { return nil }
        return url
    }

    public static func builtinCandidateURLs(for channel: String) -> [URL] {
        let urls = livePlaylistBases.compactMap { livePlaylistURL(base: $0, channel: channel) }
        guard let lastHost = UserDefaults.standard.string(forKey: lastValidProxyHostKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
            !lastHost.isEmpty
        else { return urls }
        let preferred = urls.filter { ($0.host ?? "").lowercased() == lastHost }
        let rest = urls.filter { ($0.host ?? "").lowercased() != lastHost }
        return preferred + rest
    }

    public static func rememberValidProxyHost(from url: URL) {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return }
        UserDefaults.standard.set(host, forKey: lastValidProxyHostKey)
    }

    public static func isAllowedPlaylistMasterURL(_ url: URL) -> Bool {
        isCommunityPlaylistProxyHost(url.host)
    }

    public static func isCommunityPlaylistProxyHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        return !isTwitchAdBearingPlaylistHost(host)
    }

    public static func isTwitchAdBearingPlaylistHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        if host == "usher.ttvnw.net" || host.hasSuffix(".ttvnw.net") || host == "ttvnw.net" {
            return true
        }
        if host == "twitch.tv" || host.hasSuffix(".twitch.tv") {
            return true
        }
        return false
    }
}
