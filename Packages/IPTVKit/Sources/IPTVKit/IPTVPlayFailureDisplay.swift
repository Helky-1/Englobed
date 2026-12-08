import Foundation

/// Libellé d’erreur court à afficher sur le player (HTTP / code moteur), sans secrets.
public enum IPTVPlayFailureDisplay: Sendable {
    /// Ex. `HTTP 404`, `MAX_CONNECTIONS`, `Code -11828`.
    public static func codeLabel(from message: String) -> String? {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let http = IPTVStreamBanSignal.extractHTTPStatus(from: text) {
            return "HTTP \(http)"
        }
        if IPTVStreamBanSignal.isMaxConnectionsMessage(text.lowercased()) {
            return "MAX_CONNECTIONS"
        }
        if let code = extractFoundationErrorCode(from: text) {
            return "Code \(code)"
        }
        return nil
    }

    public static func codeLabel(from error: IPTVError) -> String? {
        switch error {
        case .httpStatus(let code): return "HTTP \(code)"
        case .circuitOpen: return "CIRCUIT_OPEN"
        case .emptyPlaylist: return "EMPTY_PLAYLIST"
        case .decoding: return "DECODE"
        case .incompleteCredentials: return "CREDENTIALS"
        case .invalidBaseURL: return "BAD_URL"
        case .playlistTooLarge: return "PLAYLIST_TOO_LARGE"
        case .playlistEntryLimit: return "PLAYLIST_ENTRY_LIMIT"
        }
    }

    /// Message utilisateur + ligne code si disponible (idempotent si le code est déjà présent).
    public static func compose(friendly: String, technical: String?) -> String {
        let base = friendly.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let technical, !technical.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return base
        }
        if let code = codeLabel(from: technical) {
            return appendCode(base, code)
        }
        let short = summarize(technical)
        guard !short.isEmpty, !base.localizedCaseInsensitiveContains(short) else { return base }
        return "\(base)\n\(short)"
    }

    public static func compose(friendly: String, error: IPTVError) -> String {
        if let code = codeLabel(from: error) {
            return appendCode(friendly, code)
        }
        return compose(friendly: friendly, technical: error.localizedDescription)
    }

    /// Sépare message utilisateur / ligne code pour l’UI player.
    public static func split(_ message: String) -> (detail: String, code: String?) {
        let parts = message.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = parts.first else { return ("", nil) }
        guard parts.count > 1 else {
            if looksLikeCodeOnly(first) { return ("", first) }
            return (first, nil)
        }
        return (first, parts[1])
    }

    // MARK: - Private

    private static func appendCode(_ friendly: String, _ code: String) -> String {
        if friendly.contains(code) { return friendly }
        return "\(friendly)\n\(code)"
    }

    private static func summarize(_ message: String) -> String {
        let redacted = AppLog.redact(message)
        let line = redacted.split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !line.isEmpty else { return "" }
        if line.count <= 140 { return line }
        return String(line.prefix(137)) + "…"
    }

    private static func looksLikeCodeOnly(_ text: String) -> Bool {
        text.hasPrefix("HTTP ")
            || text.hasPrefix("Code ")
            || text == "MAX_CONNECTIONS"
            || text == "CIRCUIT_OPEN"
            || text == "EMPTY_PLAYLIST"
            || text == "DECODE"
            || text == "CREDENTIALS"
            || text == "BAD_URL"
            || text == "PLAYLIST_TOO_LARGE"
            || text == "PLAYLIST_ENTRY_LIMIT"
    }

    /// `Error Domain=… Code=-11828 "…"` / `NSOSStatusErrorDomain Code=-12938`.
    private static func extractFoundationErrorCode(from message: String) -> Int? {
        let patterns = [
            #"\bCode\s*=\s*(-?\d+)\b"#,
            #"\berror\s*code\s*[:=]?\s*(-?\d+)\b"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
                continue
            }
            let range = NSRange(message.startIndex..<message.endIndex, in: message)
            if let match = regex.firstMatch(in: message, options: [], range: range),
               match.numberOfRanges > 1,
               let codeRange = Range(match.range(at: 1), in: message),
               let code = Int(message[codeRange]) {
                return code
            }
        }
        return nil
    }
}
