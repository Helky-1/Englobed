import Foundation
import YouTubeKit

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
    public var videoSize: Int64?

    public init(notWebReady: Bool? = nil, bingeGroup: String? = nil,
                proxyHeaders: StreamProxyHeaders? = nil, filename: String? = nil,
                videoSize: Int64? = nil) {
        self.notWebReady = notWebReady
        self.bingeGroup = bingeGroup
        self.proxyHeaders = proxyHeaders
        self.filename = filename
        self.videoSize = videoSize
    }

    private enum CodingKeys: String, CodingKey {
        case notWebReady, bingeGroup, proxyHeaders, filename, videoSize
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        notWebReady = try c.decodeIfPresent(Bool.self, forKey: .notWebReady)
        bingeGroup = try c.decodeIfPresent(String.self, forKey: .bingeGroup)
        filename = try c.decodeIfPresent(String.self, forKey: .filename)
        videoSize = try? c.decodeIfPresent(Int64.self, forKey: .videoSize)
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
        try c.encodeIfPresent(videoSize, forKey: .videoSize)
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

    /// A valid YouTube video carried by Stremio's `ytId`, `externalUrl` or `url` fields.
    /// These streams are resolved asynchronously by the app, never opened as direct media URLs.
    public var youtubeVideoID: YouTubeVideoID? {
        if let ytId, !ytId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return YouTubeURLParser.videoID(from: ytId)
        }
        for candidate in [externalUrl, url] {
            guard let candidate, YouTubeURLParser.isYouTubeURL(candidate) else { continue }
            return YouTubeURLParser.videoID(from: candidate)
        }
        return nil
    }

    /// True even for a malformed YouTube reference, so it cannot fall back to direct playback.
    public var hasYouTubeReference: Bool {
        if let ytId, !ytId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return [externalUrl, url].contains { $0.map(YouTubeURLParser.isYouTubeURL) == true }
    }

    /// URL HTTP(S) pour lecture / affichage : `url`, puis média déballé (`/watch?url=`), puis `externalUrl` brut.
    /// Une page YouTube est une référence à résoudre, pas un média direct.
    public var playbackURL: String? {
        if hasYouTubeReference { return nil }
        if Self.isHTTPURLString(url) {
            return url?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let unwrapped = Self.unwrapMediaURL(externalUrl) {
            return unwrapped
        }
        if Self.isHTTPURLString(externalUrl) {
            return externalUrl?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    public var isHTTPPlayable: Bool { playbackURL != nil }

    public var isTorrentOnly: Bool {
        !isHTTPPlayable && infoHash != nil && !hasYouTubeReference
    }

    public var requestHeaders: [String: String] {
        behaviorHints?.proxyHeaders?.request ?? [:]
    }

    /// `http://` / `https://` même si `URL(string:)` échoue sur une query trop exotique.
    public static func isHTTPURLString(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("https://") || lower.hasPrefix("http://") { return true }
        guard let scheme = URL(string: trimmed)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// Déballe un lien web Nuvio/Stremio (`/watch?url=…`, `?embed=…`) vers une URL média http(s).
    /// `base` résout les chemins relatifs (`/watch?…`) contre la base addon.
    public static func unwrapMediaURL(_ raw: String?, base: String? = nil) -> String? {
        guard var candidate = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !candidate.isEmpty else {
            return nil
        }
        if candidate.hasPrefix("/"), let base, !base.isEmpty {
            let root = StremioPathEncoding.normalizeTransportURL(base)
            candidate = root + candidate
        }
        guard isHTTPURLString(candidate) else { return nil }
        if let comps = URLComponents(string: candidate) {
            let path = comps.path.lowercased()
            if path.contains("/watch") || path.hasSuffix("/watch") {
                if let encoded = comps.queryItems?.first(where: {
                    $0.name.caseInsensitiveCompare("url") == .orderedSame
                        || $0.name.caseInsensitiveCompare("embed") == .orderedSame
                })?.value {
                    let decoded = encoded.removingPercentEncoding ?? encoded
                    if isHTTPURLString(decoded) { return decoded.trimmingCharacters(in: .whitespacesAndNewlines) }
                }
            }
        }
        let lower = candidate.lowercased()
        if lower.contains(".m3u8") || lower.contains(".mp4") || lower.contains(".mpd") {
            return candidate
        }
        return nil
    }

    /// Promeut `externalUrl` (média déballé ou lien http brut, y compris relatif) vers `url`.
    public func resolvingPlayback(baseURL: String? = nil) -> StremioStream {
        if hasYouTubeReference { return self }
        if Self.isHTTPURLString(url) { return self }
        if let media = Self.unwrapMediaURL(externalUrl, base: baseURL) {
            var copy = self
            copy.url = media
            return copy
        }
        guard var candidate = externalUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !candidate.isEmpty
        else { return self }
        if candidate.hasPrefix("/"), let base = baseURL, !base.isEmpty {
            candidate = StremioPathEncoding.normalizeTransportURL(base) + candidate
        }
        guard Self.isHTTPURLString(candidate) else { return self }
        var copy = self
        copy.url = candidate
        return copy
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

    private var identity: String {
        if stream.hasYouTubeReference {
            return stream.youtubeVideoID?.rawValue ?? stream.ytId ?? stream.externalUrl ?? stream.url ?? ""
        }
        return stream.playbackURL ?? stream.url ?? stream.infoHash ?? ""
    }

    public var id: String {
        "\(addonID)|\(identity)|\(stream.displayLabel)"
    }

    public init(addonID: String, addonName: String, stream: StremioStream) {
        self.addonID = addonID
        self.addonName = addonName
        self.stream = stream
    }

    public var isPlayableOnTV: Bool {
        if stream.hasYouTubeReference {
            return stream.youtubeVideoID != nil
        }
        return stream.isHTTPPlayable
    }

    public var dedupeKey: String {
        "\(addonID.lowercased())|\(identity)|\(stream.displayLabel)"
    }
}

public enum StreamList {
    /// Dedupe on (addon, URL, label) without reordering.
    public static func deduplicated(_ options: [StreamOption]) -> [StreamOption] {
        var seen = Set<String>()
        return options.filter { seen.insert($0.dedupeKey).inserted }
    }
}
