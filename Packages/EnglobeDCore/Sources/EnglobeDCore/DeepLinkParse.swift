import Foundation

/// Cible d’un deep link `englobed://…`.
public enum DeepLinkTarget: Equatable, Sendable {
    case item(id: String)
    case play(id: String)
    /// The associated value is either a bare YouTube ID or a YouTube URL.
    case youtube(value: String)

    public var id: String {
        switch self {
        case .item(let id), .play(let id): return id
        case .youtube(let value): return value
        }
    }

    public var shouldPlay: Bool {
        if case .play = self { return true }
        return false
    }
}

/// Résultat du parsing — y compris contenu introuvable / URL invalide.
public enum DeepLinkParseResult: Equatable, Sendable {
    case ok(DeepLinkTarget)
    /// Scheme / host / chemin non reconnus.
    case invalid
    /// Host reconnu mais identifiant de contenu absent ou vide.
    case missingContent
}

public enum DeepLinkParse: Sendable {
    public static let scheme = "englobed"
    public static let itemHost = "item"
    public static let playHost = "play"
    public static let youtubeHost = "youtube"

    public static func parse(_ url: URL) -> DeepLinkParseResult {
        guard let scheme = url.scheme?.lowercased(), scheme == Self.scheme else {
            return .invalid
        }
        let host = (url.host ?? "").lowercased()
        guard host == itemHost || host == playHost || host == youtubeHost else {
            return .invalid
        }

        if host == youtubeHost {
            return parseYouTube(url)
        }

        // `englobed://item/<id>` → pathComponents ["/", "<id>"] ; parfois id en path sans slash.
        let parts = url.pathComponents.filter { $0 != "/" }
        let rawId = parts.first ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let id = rawId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return .missingContent }
        return .ok(host == playHost ? .play(id: id) : .item(id: id))
    }

    public static func parse(_ string: String) -> DeepLinkParseResult {
        guard let url = URL(string: string) else { return .invalid }
        return parse(url)
    }

    private static func parseYouTube(_ url: URL) -> DeepLinkParseResult {
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let value = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return .ok(.youtube(value: value))
        }

        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        for name in ["id", "url"] {
            if let value = query.first(where: { $0.name == name })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return .ok(.youtube(value: value))
            }
        }
        return .missingContent
    }
}
