import Foundation

public struct YouTubeVideoDetails: Equatable, Sendable {
    public let videoID: YouTubeVideoID
    public let title: String
    public let channelName: String?
    public let channelID: String?
    public let description: String?
    public let viewCount: Int?
    public let durationSeconds: Int?
    public let publishedAt: Date?
    public let thumbnailURL: String?

    public init(
        videoID: YouTubeVideoID,
        title: String,
        channelName: String? = nil,
        channelID: String? = nil,
        description: String? = nil,
        viewCount: Int? = nil,
        durationSeconds: Int? = nil,
        publishedAt: Date? = nil,
        thumbnailURL: String? = nil
    ) {
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.channelID = channelID
        self.description = description
        self.viewCount = viewCount
        self.durationSeconds = durationSeconds
        self.publishedAt = publishedAt
        self.thumbnailURL = thumbnailURL
    }
}

enum YouTubeVideoDetailsParser {
    static func details(from answer: [String: Any]) -> YouTubeVideoDetails? {
        guard let video = answer["videoDetails"] as? [String: Any],
              let rawID = video["videoId"] as? String,
              let videoID = YouTubeVideoID(rawID),
              let title = video["title"] as? String,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let microformat = (answer["microformat"] as? [String: Any])?["playerMicroformatRenderer"] as? [String: Any]
        let rawDate = (microformat?["publishDate"] as? String) ?? (microformat?["uploadDate"] as? String)
        let thumbnails = (video["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]

        return YouTubeVideoDetails(
            videoID: videoID,
            title: title,
            channelName: nonEmpty(video["author"] as? String),
            channelID: nonEmpty(video["channelId"] as? String),
            description: nonEmpty(video["shortDescription"] as? String),
            viewCount: integer(video["viewCount"]),
            durationSeconds: integer(video["lengthSeconds"]),
            publishedAt: rawDate.flatMap(date),
            thumbnailURL: thumbnails?.last?["url"] as? String
        )
    }

    static func isLive(from answer: [String: Any]) -> Bool {
        guard let video = answer["videoDetails"] as? [String: Any] else { return false }
        if let isLive = video["isLive"] as? Bool { return isLive }
        guard video["isLiveContent"] as? Bool == true else { return false }
        return integer(video["lengthSeconds"]) == 0
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }

    private static func integer(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? String { return Int(value) }
        return nil
    }

    private static func date(_ rawValue: String) -> Date? {
        guard rawValue.count == 10 else {
            return ISO8601DateFormatter().date(from: rawValue)
        }
        let dayFormatter = ISO8601DateFormatter()
        dayFormatter.formatOptions = [.withFullDate]
        return dayFormatter.date(from: rawValue)
    }
}
