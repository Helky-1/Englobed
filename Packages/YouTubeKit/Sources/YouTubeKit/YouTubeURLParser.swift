import Foundation

/// A validated YouTube video identifier (11 ASCII letters, digits, `_` or `-`).
public struct YouTubeVideoID: Hashable, Sendable, CustomStringConvertible, Codable {
    public let rawValue: String

    private static let allowedBytes = Set(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-".utf8
    )

    public init?(_ rawValue: String) {
        let candidate = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = Array(candidate.utf8)
        guard bytes.count == 11, bytes.allSatisfy(Self.allowedBytes.contains) else {
            return nil
        }
        self.rawValue = candidate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let videoID = YouTubeVideoID(rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid YouTube video ID"
            )
        }
        self = videoID
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }

    public var watchURL: URL {
        URL(string: "https://www.youtube.com/watch?v=\(rawValue)")!
    }
}

public enum YouTubeLinkClassification: Equatable, Sendable {
    case video(YouTubeVideoID)
    /// The host is YouTube, but the URL does not contain a valid video ID.
    case invalidYouTube
    case notYouTube
}

/// Parses the small set of YouTube links accepted by the link-player MVP.
/// It intentionally does not pretend that every YouTube page is a playable video.
public enum YouTubeURLParser: Sendable {
    public static func classify(_ rawValue: String) -> YouTubeLinkClassification {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return .notYouTube }

        // A bare ID is accepted by the manual entry screen and by Stremio's `ytId`.
        if let id = YouTubeVideoID(value) {
            return .video(id)
        }

        guard let url = normalizedURL(value), let host = normalizedHost(url) else {
            return .notYouTube
        }
        guard isYouTubeHost(host) else { return .notYouTube }
        guard let id = videoID(in: url, host: host) else { return .invalidYouTube }
        return .video(id)
    }

    public static func videoID(from rawValue: String) -> YouTubeVideoID? {
        if case .video(let id) = classify(rawValue) {
            return id
        }
        return nil
    }

    public static func isYouTubeURL(_ rawValue: String) -> Bool {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = normalizedURL(value), let host = normalizedHost(url) else {
            return false
        }
        return isYouTubeHost(host)
    }

    private static func normalizedURL(_ value: String) -> URL? {
        if let url = URL(string: value), url.scheme != nil {
            return url
        }
        // Make common pasted values such as `youtu.be/<id>` useful without
        // accepting arbitrary strings as URLs.
        guard value.contains("."), !value.contains(" ") else { return nil }
        return URL(string: "https://\(value)")
    }

    private static func normalizedHost(_ url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func isYouTubeHost(_ host: String) -> Bool {
        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            return true
        }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            return true
        }
        return host == "youtube-nocookie.com" || host.hasSuffix(".youtube-nocookie.com")
    }

    private static func videoID(in url: URL, host: String) -> YouTubeVideoID? {
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }

        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            return parts.first.flatMap(YouTubeVideoID.init)
        }

        if let queryID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "v" })?.value,
           let id = YouTubeVideoID(queryID) {
            return id
        }

        guard parts.count >= 2 else { return nil }
        let route = parts[0].lowercased()
        guard ["embed", "shorts", "live", "v", "watch"].contains(route) else {
            return nil
        }
        return YouTubeVideoID(parts[1])
    }
}
