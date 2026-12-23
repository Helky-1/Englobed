import Foundation

public struct YouTubeChannelID: Hashable, Sendable, CustomStringConvertible, Codable {
    public let rawValue: String

    private static let allowedBytes = Set(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-".utf8
    )

    public init?(_ rawValue: String) {
        let candidate = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = Array(candidate.utf8)
        guard bytes.count == 24,
              candidate.hasPrefix("UC"),
              bytes.dropFirst(2).allSatisfy(Self.allowedBytes.contains) else {
            return nil
        }
        self.rawValue = candidate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let channelID = YouTubeChannelID(rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid YouTube channel ID"
            )
        }
        self = channelID
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }
}
