import Foundation

public struct YouTubeCaptionTrack: Equatable, Sendable {
    public let id: String
    public let languageCode: String
    public let name: String
    public let kind: String?
    public let translationLanguageCode: String?
    public let url: URL

    public var isAutomatic: Bool {
        kind == "asr"
    }

    public var isTranslation: Bool {
        translationLanguageCode != nil
    }

    public var webVTTURL: URL? {
        if let translationLanguageCode, !Self.isValidLanguageCode(translationLanguageCode) {
            return nil
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let query = components.percentEncodedQuery ?? ""
        let items = query.isEmpty
            ? []
            : query.split(separator: "&", omittingEmptySubsequences: false).map(String.init)
        let retained = items.filter { item in
            let key = item.split(separator: "=", maxSplits: 1).first
            return key != "fmt" && (translationLanguageCode == nil || key != "tlang")
        }
        var updated = retained + ["fmt=vtt"]
        if let translationLanguageCode {
            updated.append("tlang=\(translationLanguageCode)")
        }
        components.percentEncodedQuery = updated.joined(separator: "&")
        return components.url
    }

    public init(
        id: String,
        languageCode: String,
        name: String,
        kind: String? = nil,
        translationLanguageCode: String? = nil,
        url: URL
    ) {
        self.id = id
        self.languageCode = languageCode
        self.name = name
        self.kind = kind
        self.translationLanguageCode = translationLanguageCode
        self.url = url
    }

    static func isValidLanguageCode(_ code: String) -> Bool {
        guard !code.isEmpty else { return false }
        return code.utf8.allSatisfy { byte in
            (65...90).contains(byte) || (97...122).contains(byte)
                || (48...57).contains(byte) || byte == 45
        }
    }
}

enum YouTubeCaptionParser {
    static func tracks(from answer: [String: Any]) -> [YouTubeCaptionTrack] {
        guard let captions = answer["captions"] as? [String: Any],
              let renderer = captions["playerCaptionsTracklistRenderer"] as? [String: Any],
              let tracks = renderer["captionTracks"] as? [[String: Any]] else {
            return []
        }
        let sourceTracks = tracks.compactMap(sourceTrack)
        let translationLanguages = renderer["translationLanguages"] as? [[String: Any]] ?? []
        return sourceTracks + sourceTracks.flatMap { source in
            translatedTracks(for: source, languages: translationLanguages)
        }
    }

    private static func sourceTrack(from track: [String: Any]) -> YouTubeCaptionTrack? {
        guard let languageCode = track["languageCode"] as? String,
              !languageCode.isEmpty,
              let rawURL = track["baseUrl"] as? String,
              let url = URL(string: rawURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return YouTubeCaptionTrack(
            id: (track["id"] as? String) ?? languageCode,
            languageCode: languageCode,
            name: text(of: track["name"]) ?? languageCode,
            kind: track["kind"] as? String,
            url: url
        )
    }

    private static func translatedTracks(
        for source: YouTubeCaptionTrack,
        languages: [[String: Any]]
    ) -> [YouTubeCaptionTrack] {
        var seen: Set<String> = []
        return languages.compactMap { language in
            guard let code = language["languageCode"] as? String,
                  YouTubeCaptionTrack.isValidLanguageCode(code),
                  code.lowercased() != source.languageCode.lowercased(),
                  seen.insert(code.lowercased()).inserted else {
                return nil
            }
            let targetName = nonEmpty(language["languageName"] as? String)
                ?? text(of: language["name"])
                ?? code
            return YouTubeCaptionTrack(
                id: "\(source.id).translated.\(code)",
                languageCode: code,
                name: "\(targetName) — \(source.name)",
                kind: source.kind,
                translationLanguageCode: code,
                url: source.url
            )
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private static func text(of object: Any?) -> String? {
        guard let dict = object as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String, !simple.isEmpty {
            return simple
        }
        guard let runs = dict["runs"] as? [[String: Any]] else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined()
        return joined.isEmpty ? nil : joined
    }
}
