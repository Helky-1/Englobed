import Foundation
import YouTubeKit

public struct YouTubeLocalVideoMetadata: Codable, Equatable, Sendable {
    public static let maximumTextLength = 500
    public static let maximumThumbnailLength = 2_048

    public let videoID: YouTubeVideoID
    public let title: String?
    public let channelName: String?
    public let channelID: YouTubeChannelID?
    public let thumbnailURL: String?
    public let durationSeconds: Int?
    public let origin: YouTubeLocalPlaybackOrigin
    public let isShort: Bool?

    public init(
        videoID: YouTubeVideoID,
        title: String? = nil,
        channelName: String? = nil,
        channelID: YouTubeChannelID? = nil,
        thumbnailURL: String? = nil,
        durationSeconds: Int? = nil,
        origin: YouTubeLocalPlaybackOrigin = .youtube,
        isShort: Bool? = nil
    ) {
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.channelID = channelID
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds
        self.origin = origin
        self.isShort = isShort
    }

    public func validated() -> YouTubeLocalVideoMetadata {
        YouTubeLocalVideoMetadata(
            videoID: videoID,
            title: Self.normalizedText(title),
            channelName: Self.normalizedText(channelName),
            channelID: channelID,
            thumbnailURL: Self.validatedThumbnailURL(thumbnailURL),
            durationSeconds: durationSeconds.flatMap { $0 > 0 ? $0 : nil },
            origin: origin,
            isShort: isShort
        )
    }

    public static func validatedThumbnailURL(_ rawValue: String?) -> String? {
        guard let rawValue,
              rawValue.count <= maximumThumbnailLength,
              let components = URLComponents(string: rawValue),
              components.scheme?.lowercased() == "https",
              components.host?.isEmpty == false,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            return nil
        }
        return components.string
    }

    private static func normalizedText(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= maximumTextLength else { return nil }
        return value
    }
}
