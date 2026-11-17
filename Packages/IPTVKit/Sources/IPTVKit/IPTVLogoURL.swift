import Foundation

/// Normalise `tvg-logo` / `stream_icon` → URL http(s) absolue.
/// Gère : relatif, `//cdn…`, guillemets, espaces, hôte sans scheme.
public enum IPTVLogoURL {
    public static func resolve(_ raw: String?, relativeTo baseURL: URL? = nil) -> URL? {
        guard var trimmed = sanitize(raw), !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("//") {
            let scheme = (baseURL?.scheme?.lowercased() == "https") ? "https" : "http"
            trimmed = "\(scheme):\(trimmed)"
        } else if looksLikeHostPath(trimmed) {
            trimmed = "http://\(trimmed)"
        }

        if let url = absoluteHTTPURL(trimmed) {
            return url
        }

        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: Self.logoAllowed),
           encoded != trimmed,
           let url = absoluteHTTPURL(encoded) {
            return url
        }

        guard let base = baseURL else { return nil }
        if let relative = URL(string: trimmed, relativeTo: base)?.absoluteURL,
           isHTTP(relative) {
            return relative
        }
        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: Self.logoAllowed),
           let relative = URL(string: encoded, relativeTo: base)?.absoluteURL,
           isHTTP(relative) {
            return relative
        }
        return nil
    }

    private static func sanitize(_ raw: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        if text.count >= 2 {
            let first = text.first!
            let last = text.last!
            if (first == "\"" && last == "\"") || (first == "'" && last == "'") {
                text = String(text.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return text.isEmpty ? nil : text
    }

    /// `cdn.example.com/logos/tf1.png` sans scheme ni slash initial.
    private static func looksLikeHostPath(_ raw: String) -> Bool {
        guard !raw.contains("://"), !raw.hasPrefix("/"), !raw.hasPrefix(".") else { return false }
        guard let slash = raw.firstIndex(of: "/") else { return false }
        let host = raw[..<slash]
        return host.contains(".") && !host.contains(" ")
    }

    private static func absoluteHTTPURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), isHTTP(url) else { return nil }
        return url
    }

    private static func isHTTP(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// Autorise lettres / chiffres / ponctuation d’URL courante ; encode espaces et caractères « sales ».
    private static let logoAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.formUnion(CharacterSet(charactersIn: ":/?#[]@!$&'()*+,;=-._~%"))
        set.insert(charactersIn: "/")
        return set
    }()
}
