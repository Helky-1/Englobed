import Foundation

public struct YouTubeCaptionTrack: Equatable, Sendable {
    public let id: String
    public let languageCode: String
    public let name: String
    public let kind: String?
    public let url: URL

    public var isAutomatic: Bool {
        kind == "asr"
    }

    public var webVTTURL: URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let query = components.percentEncodedQuery ?? ""
        let items = query.isEmpty
            ? []
            : query.split(separator: "&", omittingEmptySubsequences: false).map(String.init)
        let retained = items.filter { item in
            item.split(separator: "=", maxSplits: 1).first != "fmt"
        }
        components.percentEncodedQuery = (retained + ["fmt=vtt"]).joined(separator: "&")
        return components.url
    }

    public init(
        id: String,
        languageCode: String,
        name: String,
        kind: String? = nil,
        url: URL
    ) {
        self.id = id
        self.languageCode = languageCode
        self.name = name
        self.kind = kind
        self.url = url
    }
}

enum YouTubeCaptionParser {
    static func tracks(from answer: [String: Any]) -> [YouTubeCaptionTrack] {
        guard let captions = answer["captions"] as? [String: Any],
              let renderer = captions["playerCaptionsTracklistRenderer"] as? [String: Any],
              let tracks = renderer["captionTracks"] as? [[String: Any]] else {
            return []
        }
        return tracks.compactMap { track in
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
