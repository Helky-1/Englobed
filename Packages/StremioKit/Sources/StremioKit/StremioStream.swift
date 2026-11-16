import Foundation

/// `behaviorHints.proxyHeaders`: SDK form `{ request, response }`, or flat `[String:String]` (EngloB).
public struct StreamProxyHeaders: Hashable, Sendable {
    public var request: [String: String]
    public var response: [String: String]

    public init(request: [String: String] = [:], response: [String: String] = [:]) {
        self.request = request
        self.response = response
    }
}

extension StreamProxyHeaders: Codable {
    private enum CodingKeys: String, CodingKey { case request, response }

    public init(from decoder: Decoder) throws {
        if let flat = try? decoder.singleValueContainer().decode([String: String].self) {
            request = flat
            response = [:]
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        request = (try? c.decode([String: String].self, forKey: .request)) ?? [:]
        response = (try? c.decode([String: String].self, forKey: .response)) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(request, forKey: .request)
        try c.encode(response, forKey: .response)
    }
}

public struct StreamBehaviorHints: Codable, Hashable, Sendable {
    public var notWebReady: Bool?
    public var bingeGroup: String?
    public var proxyHeaders: StreamProxyHeaders?
    public var filename: String?

    public init(notWebReady: Bool? = nil, bingeGroup: String? = nil,
                proxyHeaders: StreamProxyHeaders? = nil, filename: String? = nil) {
        self.notWebReady = notWebReady
        self.bingeGroup = bingeGroup
        self.proxyHeaders = proxyHeaders
        self.filename = filename
    }

    private enum CodingKeys: String, CodingKey {
        case notWebReady, bingeGroup, proxyHeaders, filename
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        notWebReady = try c.decodeIfPresent(Bool.self, forKey: .notWebReady)
        bingeGroup = try c.decodeIfPresent(String.self, forKey: .bingeGroup)
        filename = try c.decodeIfPresent(String.self, forKey: .filename)
        // A failed proxyHeaders decode must not drop the whole stream.
        if c.contains(.proxyHeaders) {
            proxyHeaders = try? c.decode(StreamProxyHeaders.self, forKey: .proxyHeaders)
        } else {
            proxyHeaders = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(notWebReady, forKey: .notWebReady)
        try c.encodeIfPresent(bingeGroup, forKey: .bingeGroup)
        try c.encodeIfPresent(proxyHeaders, forKey: .proxyHeaders)
        try c.encodeIfPresent(filename, forKey: .filename)
    }
}

public struct StremioStream: Codable, Hashable, Sendable {
    public var url: String?
    public var title: String?
    public var name: String?
    public var description: String?
    public var infoHash: String?
    public var fileIdx: Int?
    public var ytId: String?
    public var externalUrl: String?
    public var behaviorHints: StreamBehaviorHints?

    public init(url: String? = nil, title: String? = nil, name: String? = nil, description: String? = nil,
                infoHash: String? = nil, fileIdx: Int? = nil, ytId: String? = nil, externalUrl: String? = nil,
                behaviorHints: StreamBehaviorHints? = nil) {
        self.url = url
        self.title = title
        self.name = name
        self.description = description
        self.infoHash = infoHash
        self.fileIdx = fileIdx
        self.ytId = ytId
        self.externalUrl = externalUrl
        self.behaviorHints = behaviorHints
    }

    /// Display label: `behaviorHints.filename`, else longest among title / description / name.
    public var displayLabel: String {
        if let filename = behaviorHints?.filename, !filename.isEmpty { return filename }
        return [title, description, name]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .max(by: { $0.count < $1.count }) ?? name ?? title ?? description ?? "Stream"
    }

    public var isHTTPPlayable: Bool {
        guard let url, let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    public var isTorrentOnly: Bool {
        !isHTTPPlayable && infoHash != nil && ytId == nil && externalUrl == nil
    }

    public var requestHeaders: [String: String] {
        behaviorHints?.proxyHeaders?.request ?? [:]
    }
}

public struct StreamsResponse: Codable, Hashable, Sendable {
    public var streams: [StremioStream]
}

/// Stream as shown in the version picker, tagged with its addon.
public struct StreamOption: Hashable, Sendable, Identifiable {
    public var addonID: String
    public var addonName: String
    public var stream: StremioStream

    public var id: String {
        "\(addonID)|\(stream.url ?? stream.infoHash ?? "")|\(stream.displayLabel)"
    }

    public init(addonID: String, addonName: String, stream: StremioStream) {
        self.addonID = addonID
        self.addonName = addonName
        self.stream = stream
    }

    public var dedupeKey: String {
        "\(addonID.lowercased())|\(stream.url ?? "")|\(stream.displayLabel)"
    }
}

public enum StreamList {
    /// Dedupe on (addon, URL, label) without reordering.
    public static func deduplicated(_ options: [StreamOption]) -> [StreamOption] {
        var seen = Set<String>()
        return options.filter { seen.insert($0.dedupeKey).inserted }
    }
}
