import Foundation

/// Cible d’un deep link `englobed://…`.
public enum DeepLinkTarget: Equatable, Sendable {
    /// Contenu Stremio visé par le lien (fiche ou lecture).
    case content(DeepLinkContent)
    /// The associated value is either a bare YouTube ID or a YouTube URL.
    case youtube(value: String)

    public var id: String {
        switch self {
        case .content(let content): return content.id
        case .youtube(let value): return value
        }
    }

    public var type: String? {
        if case .content(let content) = self { return content.type }
        return nil
    }

    /// Série parente quand le lien la précise (`series`, épisodes Top Shelf).
    public var seriesID: String? {
        if case .content(let content) = self { return content.seriesID }
        return nil
    }

    public var shouldPlay: Bool {
        if case .content(let content) = self { return content.shouldPlay }
        return false
    }
}

/// Un contenu Stremio visé par un lien `englobed://item|play/<id>`.
public struct DeepLinkContent: Equatable, Sendable {
    public let id: String
    /// `movie`, `series` ou `episode` quand le lien le précise.
    public let type: String?
    /// Série parente quand le lien la précise (paramètre `series`).
    public let seriesID: String?
    public let shouldPlay: Bool

    public init(id: String, type: String? = nil, seriesID: String? = nil, shouldPlay: Bool) {
        self.id = id
        self.type = type
        self.seriesID = seriesID
        self.shouldPlay = shouldPlay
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
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let requestedType = queryItems.first(where: { $0.name == "type" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let type = ["movie", "series", "episode"].contains(requestedType ?? "") ? requestedType : nil
        let requestedSeries = queryItems.first(where: { $0.name == "series" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let seriesID = requestedSeries.flatMap { $0.isEmpty ? nil : $0 }
        return .ok(.content(DeepLinkContent(
            id: id,
            type: type,
            seriesID: seriesID,
            shouldPlay: host == playHost
        )))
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
