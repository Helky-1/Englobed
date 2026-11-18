import Foundation

/// Cible d’un deep link `englobed://…`.
public enum DeepLinkTarget: Equatable, Sendable {
    case item(id: String)
    case play(id: String)

    public var id: String {
        switch self {
        case .item(let id), .play(let id): return id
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

    public static func parse(_ url: URL) -> DeepLinkParseResult {
        guard let scheme = url.scheme?.lowercased(), scheme == Self.scheme else {
            return .invalid
        }
        let host = (url.host ?? "").lowercased()
        guard host == itemHost || host == playHost else {
            return .invalid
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
}
