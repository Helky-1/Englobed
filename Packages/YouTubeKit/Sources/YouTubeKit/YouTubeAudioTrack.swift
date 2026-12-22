import Foundation

public struct YouTubeAudioTrack: Equatable, Sendable {
    public let id: String
    public let languageCode: String
    public let name: String
    public let isDefault: Bool
    public let itag: Int?
    public let bitrate: Int?
    public let mimeType: String?
    public let url: URL?

    public init(
        id: String,
        languageCode: String,
        name: String,
        isDefault: Bool = false,
        itag: Int? = nil,
        bitrate: Int? = nil,
        mimeType: String? = nil,
        url: URL? = nil
    ) {
        self.id = id
        self.languageCode = languageCode
        self.name = name
        self.isDefault = isDefault
        self.itag = itag
        self.bitrate = bitrate
        self.mimeType = mimeType
        self.url = url
    }
}

enum YouTubeAudioParser {
    static func tracks(from streaming: [String: Any]) -> [YouTubeAudioTrack] {
        let formats = (streaming["adaptiveFormats"] as? [[String: Any]]) ?? []
        return formats.compactMap { format in
            guard let metadata = format["audioTrack"] as? [String: Any],
                  let id = metadata["id"] as? String,
                  !id.isEmpty else {
                return nil
            }
            let languageCode = id.split(separator: ".").first.map(String.init) ?? id
            let displayName = (metadata["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return YouTubeAudioTrack(
                id: id,
                languageCode: languageCode,
                name: displayName ?? languageCode,
                isDefault: (metadata["audioIsDefault"] as? Bool) ?? false,
                itag: format["itag"] as? Int,
                bitrate: (format["bitrate"] as? Int) ?? (format["averageBitrate"] as? Int),
                mimeType: format["mimeType"] as? String,
                url: httpURL(from: format["url"] as? String)
            )
        }
    }

    private static func httpURL(from rawURL: String?) -> URL? {
        guard let rawURL, let url = URL(string: rawURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }
}
