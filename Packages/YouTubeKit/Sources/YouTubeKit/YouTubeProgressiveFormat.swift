import Foundation

public struct YouTubeProgressiveFormat: Equatable, Sendable, Identifiable {
    public let url: URL
    public let itag: Int?
    public let height: Int?
    public let bitrate: Int?
    public let mimeType: String?
    public let qualityLabel: String?

    public var id: String {
        itag.map(String.init) ?? url.absoluteString
    }

    public init(
        url: URL,
        itag: Int? = nil,
        height: Int? = nil,
        bitrate: Int? = nil,
        mimeType: String? = nil,
        qualityLabel: String? = nil
    ) {
        self.url = url
        self.itag = itag
        self.height = height
        self.bitrate = bitrate
        self.mimeType = mimeType
        self.qualityLabel = qualityLabel
    }
}

enum YouTubeProgressiveParser {
    static func formats(from streaming: [String: Any]) -> [YouTubeProgressiveFormat] {
        let formats = (streaming["formats"] as? [[String: Any]]) ?? []
        return formats.compactMap { format in
            guard let rawURL = format["url"] as? String,
                  let url = URL(string: rawURL) else {
                return nil
            }
            return YouTubeProgressiveFormat(
                url: url,
                itag: format["itag"] as? Int,
                height: format["height"] as? Int,
                bitrate: (format["bitrate"] as? Int) ?? (format["averageBitrate"] as? Int),
                mimeType: format["mimeType"] as? String,
                qualityLabel: format["qualityLabel"] as? String
            )
        }
    }
}
