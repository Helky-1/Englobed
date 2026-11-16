import Foundation

public struct StremioSubtitle: Codable, Hashable, Sendable {
    public var id: String?
    public var url: String
    public var lang: String?
    public var encoding: String?

    public init(id: String? = nil, url: String, lang: String? = nil, encoding: String? = nil) {
        self.id = id
        self.url = url
        self.lang = lang
        self.encoding = encoding
    }

    public var stableID: String { id ?? url }

    public var isHTTP: Bool {
        guard let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }
}

public struct SubtitlesResponse: Codable, Hashable, Sendable {
    public var subtitles: [StremioSubtitle]
}
