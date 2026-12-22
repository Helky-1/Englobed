import Foundation

public struct YouTubeUpNextItem: Equatable, Sendable {
    public let videoID: YouTubeVideoID
    public let title: String
    public let channelName: String?
    public let channelID: String?
    public let durationSeconds: Int?
    public let thumbnailURL: String?
    public let viewCountText: String?
    public let publishedTimeText: String?
    public let isLive: Bool
    public let isShort: Bool

    public init(
        videoID: YouTubeVideoID,
        title: String,
        channelName: String? = nil,
        channelID: String? = nil,
        durationSeconds: Int? = nil,
        thumbnailURL: String? = nil,
        viewCountText: String? = nil,
        publishedTimeText: String? = nil,
        isLive: Bool = false,
        isShort: Bool = false
    ) {
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.channelID = channelID
        self.durationSeconds = durationSeconds
        self.thumbnailURL = thumbnailURL
        self.viewCountText = viewCountText
        self.publishedTimeText = publishedTimeText
        self.isLive = isLive
        self.isShort = isShort
    }
}
