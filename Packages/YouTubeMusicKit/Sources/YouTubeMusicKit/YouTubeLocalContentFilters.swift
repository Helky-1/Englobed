import Foundation
import YouTubeKit

public struct YouTubeLocalHiddenVideo: Codable, Equatable, Sendable, Identifiable {
    public let metadata: YouTubeLocalVideoMetadata
    public let addedAt: TimeInterval

    public var id: String { metadata.videoID.rawValue }

    public init(metadata: YouTubeLocalVideoMetadata, addedAt: TimeInterval) {
        self.metadata = metadata
        self.addedAt = addedAt
    }

    public func validated() -> YouTubeLocalHiddenVideo? {
        guard addedAt.isFinite, addedAt >= 0 else { return nil }
        return YouTubeLocalHiddenVideo(
            metadata: metadata.validated(),
            addedAt: addedAt
        )
    }
}

public struct YouTubeLocalContentFilters: Codable, Equatable, Sendable {
    public var hiddenVideos: [YouTubeLocalHiddenVideo]
    public var hiddenChannels: [YouTubeLocalSubscription]
    public var hidesShorts: Bool

    public static let empty = YouTubeLocalContentFilters()

    public init(
        hiddenVideos: [YouTubeLocalHiddenVideo] = [],
        hiddenChannels: [YouTubeLocalSubscription] = [],
        hidesShorts: Bool = false
    ) {
        self.hiddenVideos = hiddenVideos
        self.hiddenChannels = hiddenChannels
        self.hidesShorts = hidesShorts
    }

    public func allows(
        videoID: YouTubeVideoID,
        channelID: YouTubeChannelID?,
        isShort: Bool?
    ) -> Bool {
        if hidesShorts, isShort == true { return false }
        if hiddenVideos.contains(where: { $0.metadata.videoID == videoID }) { return false }
        if let channelID, hiddenChannels.contains(where: { $0.channelID == channelID }) {
            return false
        }
        return true
    }

    public func allows(channelID: YouTubeChannelID) -> Bool {
        !hiddenChannels.contains { $0.channelID == channelID }
    }
}
