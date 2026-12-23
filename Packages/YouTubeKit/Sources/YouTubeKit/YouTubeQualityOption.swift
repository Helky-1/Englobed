import Foundation

public struct YouTubeQualityOption: Equatable, Sendable, Identifiable {
    public let id: String
    public let url: URL
    public let kind: YouTubeStreamKind
    public let itag: Int?
    public let height: Int?
    public let bitrate: Int?
    public let qualityLabel: String?

    public init(
        id: String,
        url: URL,
        kind: YouTubeStreamKind,
        itag: Int? = nil,
        height: Int? = nil,
        bitrate: Int? = nil,
        qualityLabel: String? = nil
    ) {
        self.id = id
        self.url = url
        self.kind = kind
        self.itag = itag
        self.height = height
        self.bitrate = bitrate
        self.qualityLabel = qualityLabel
    }
}
