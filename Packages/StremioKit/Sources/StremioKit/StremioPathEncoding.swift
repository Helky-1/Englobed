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
        var extras: [String: String] = [:]
        if let search, !search.isEmpty { extras["search"] = search }
        if let skip, skip > 0 { extras["skip"] = String(skip) }
        return extrasSegment(extras)
    }

    /// Extra segment from arbitrary catalog extras (`genre=Action&skip=40`).
    /// Values for `search` use search encoding; other keys use path-segment encoding.
    public static func extrasSegment(_ extras: [String: String]) -> String? {
        let parts = extras
            .filter { !$0.key.isEmpty && !$0.value.isEmpty }
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { key, value -> String in
                let encoded: String
                if key.caseInsensitiveCompare("search") == .orderedSame {
                    encoded = searchValue(value)
                } else {
                    encoded = pathSegment(value)
                }
                return "\(key)=\(encoded)"
            }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: "&")
    }

    /// Addon base: strip query/fragment, trailing `/manifest.json`, and trailing `/`.
    /// Query must go first — otherwise `…/manifest.json?f=all` never matches the suffix
    /// and catalog URLs become `…/manifest.json?f=all/catalog/…` (Nuvio Sports, etc.).
    public static func normalizeTransportURL(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let query = text.firstIndex(of: "?") {
            text = String(text[..<query])
        }
        if let fragment = text.firstIndex(of: "#") {
            text = String(text[..<fragment])
        }
        while text.hasSuffix("/") { text.removeLast() }
        if text.lowercased().hasSuffix("/manifest.json") {
            text = String(text.dropLast("/manifest.json".count))
            while text.hasSuffix("/") { text.removeLast() }
        }
        return text
    }
}
