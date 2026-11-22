import Foundation

/// Proxies playlist HLS community (pas Usher Twitch).
/// Query params alignés sur XtraATV / luminous (`fast_bread`, codecs Enhanced Broadcasting).
public enum TwitchProxyConfig {
    public static let lastValidProxyHostKey = "com.englobed.twitch.lastValidProxyHost"
    public static let customPlaylistProxyURLKey = "customPlaylistProxyURL"

    /// Codecs demandés pour exposer le 1440p (HEVC / AV1) quand le proxy le fournit.
    public static let supportedCodecsQueryValue = "av1,h265,h264"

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

    private static let failedHostLock = NSLock()
    /// Protégé par `failedHostLock` ; `nonisolated(unsafe)` pour Swift 6 (#MutableGlobalVariable).
    nonisolated(unsafe) private static var failedHosts: [String: Date] = [:]
    private static let failedHostTTL: TimeInterval = 10 * 60

    public static func livePlaylistURL(base: String, channel: String) -> URL? {
        let login = channel.lowercased()
        var comps = URLComponents(string: "\(base)/\(login)")
        comps?.queryItems = playlistQueryItems(existing: nil)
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
        let rawURL: URL?
        if hasPlaceholder {
            let expanded = trimmed
                .replacingOccurrences(of: "$channel", with: login)
                .replacingOccurrences(of: "{channel}", with: login)
                .replacingOccurrences(of: "[channel]", with: login)
            rawURL = URL(string: expanded)
        } else {
            let base = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            rawURL = livePlaylistURL(base: base, channel: login)
        }
        guard let rawURL, let enriched = ensuringPlaylistQueryItems(rawURL),
              isAllowedPlaylistMasterURL(enriched)
        else { return nil }
        return enriched
    }

    public static func builtinCandidateURLs(for channel: String) -> [URL] {
        let urls = livePlaylistBases
            .compactMap { livePlaylistURL(base: $0, channel: channel) }
            .filter { !isFailedProxyHost($0.host) }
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
        clearFailedProxyHost(host)
        UserDefaults.standard.set(host, forKey: lastValidProxyHostKey)
    }

    public static func markFailedProxyHost(_ host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else { return }
        failedHostLock.lock()
        failedHosts[host] = Date()
        failedHostLock.unlock()
    }

    public static func clearFailedProxyHost(_ host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else { return }
        failedHostLock.lock()
        failedHosts.removeValue(forKey: host)
        failedHostLock.unlock()
    }

    public static func isFailedProxyHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        failedHostLock.lock()
        defer { failedHostLock.unlock() }
        guard let at = failedHosts[host] else { return false }
        if Date().timeIntervalSince(at) >= failedHostTTL {
            failedHosts.removeValue(forKey: host)
            return false
        }
        return true
    }

    /// Remet les échecs en mémoire (tests).
    public static func resetFailedProxyHostsForTests() {
        failedHostLock.lock()
        failedHosts.removeAll()
        failedHostLock.unlock()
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

    /// Master « proxy » dont les variantes pointent encore vers le CDN Twitch (pubs stitchées possibles).
    public static func masterPassesThroughTwitchCDN(body: String, masterURL: URL) -> Bool {
        TwitchHLSMasterParser.parse(body: body, masterURL: masterURL)
            .contains { isTwitchAdBearingPlaylistHost($0.playlistURL?.host) }
    }

    /// Query items playlist (XtraATV `addQueryParams`).
    public static func playlistQueryItems(existing: [URLQueryItem]?) -> [URLQueryItem] {
        var items = existing ?? []
        func set(_ name: String, _ value: String) {
            if items.contains(where: { $0.name == name }) { return }
            items.append(URLQueryItem(name: name, value: value))
        }
        set("allow_source", "true")
        set("allow_audio_only", "true")
        set("fast_bread", "true")
        set("include_unavailable", "true")
        set("supported_codecs", supportedCodecsQueryValue)
        return items
    }

    public static func ensuringPlaylistQueryItems(_ url: URL) -> URL? {
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let existing = comps?.queryItems
        comps?.queryItems = playlistQueryItems(existing: existing)
        return comps?.url
    }
}
