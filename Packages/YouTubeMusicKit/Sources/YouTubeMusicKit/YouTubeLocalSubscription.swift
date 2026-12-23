import Foundation
import YouTubeKit

public struct YouTubeLocalSubscription: Codable, Equatable, Sendable, Identifiable {
    public let channelID: YouTubeChannelID
    public let title: String
    public let thumbnailURL: String?
    public let addedAt: TimeInterval

    public var id: String { channelID.rawValue }

    public init(
        channelID: YouTubeChannelID,
        title: String,
        thumbnailURL: String? = nil,
        addedAt: TimeInterval
    ) {
        self.channelID = channelID
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.addedAt = addedAt
    }

    public func validated() -> YouTubeLocalSubscription? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty,
              title.count <= YouTubeLocalVideoMetadata.maximumTextLength,
              addedAt.isFinite,
              addedAt >= 0 else {
            return nil
        }
        return YouTubeLocalSubscription(
            channelID: channelID,
            title: title,
            thumbnailURL: YouTubeLocalVideoMetadata.validatedThumbnailURL(thumbnailURL),
            addedAt: addedAt
        )
    }
}
