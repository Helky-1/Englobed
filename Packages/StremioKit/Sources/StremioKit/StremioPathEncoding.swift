import Foundation

/// Path / query encoding for addon resource URLs (annexe A.4).
public enum StremioPathEncoding {
    /// Path segment: keep `- . _ ~ : @` unescaped (episode ids like `tt123:1:2`).
    public static func pathSegment(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~:@")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// `search` value: only alphanumerics and `- . _ ~` stay raw.
    public static func searchValue(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// Extra segment `search=…&skip=…` — after assembly, keep `=` and `&`.
    public static func extrasSegment(search: String?, skip: Int?) -> String? {
        var parts: [String] = []
        if let search, !search.isEmpty {
            parts.append("search=\(searchValue(search))")
        }
        if let skip, skip > 0 {
            parts.append("skip=\(skip)")
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: "&")
    }

    /// Addon base: strip trailing `/manifest.json` and trailing `/`.
    public static func normalizeTransportURL(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if text.lowercased().hasSuffix("/manifest.json") {
            text = String(text.dropLast("/manifest.json".count))
            while text.hasSuffix("/") { text.removeLast() }
        }
        return text
    }
}
