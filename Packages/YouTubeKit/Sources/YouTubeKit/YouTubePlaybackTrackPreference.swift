import Foundation

public struct YouTubePlaybackTrackPreference: Codable, Equatable, Sendable {
    public let id: String
    public let languageCode: String?
    public let name: String
    public let kind: String?
    public let translationLanguageCode: String?
    public let codec: String?
    public let channels: Int?
    public let isCommentary: Bool
    public let isVisualImpaired: Bool

    public init(
        id: String,
        languageCode: String? = nil,
        name: String = "",
        kind: String? = nil,
        translationLanguageCode: String? = nil,
        codec: String? = nil,
        channels: Int? = nil,
        isCommentary: Bool = false,
        isVisualImpaired: Bool = false
    ) {
        self.id = id
        self.languageCode = languageCode
        self.name = name
        self.kind = kind
        self.translationLanguageCode = translationLanguageCode
        self.codec = codec
        self.channels = channels
        self.isCommentary = isCommentary
        self.isVisualImpaired = isVisualImpaired
    }

    public static func audio(
        languageCode: String?,
        name: String,
        codec: String?,
        channels: Int,
        isCommentary: Bool,
        isVisualImpaired: Bool
    ) -> Self {
        let language = Self.stableComponent(languageCode) ?? "und"
        let codec = Self.stableComponent(codec) ?? "unknown"
        let id = "audio.\(language).\(codec).\(channels).\(isCommentary ? 1 : 0).\(isVisualImpaired ? 1 : 0)"
        return Self(
            id: id,
            languageCode: languageCode,
            name: name,
            codec: codec,
            channels: channels,
            isCommentary: isCommentary,
            isVisualImpaired: isVisualImpaired
        )
    }

    public static func caption(_ track: YouTubeCaptionTrack) -> Self {
        let language = Self.stableComponent(track.languageCode) ?? "und"
        let kind = Self.stableComponent(track.kind) ?? "manual"
        let translation = Self.stableComponent(track.translationLanguageCode) ?? "source"
        return Self(
            id: "caption.\(language).\(kind).\(translation)",
            languageCode: track.languageCode,
            name: track.name,
            kind: track.kind,
            translationLanguageCode: track.translationLanguageCode
        )
    }

    public var isValid: Bool {
        guard (1...256).contains(id.count),
              name.count <= 500,
              languageCode.map({ $0.count <= 35 }) != false,
              kind.map({ $0.count <= 64 }) != false,
              translationLanguageCode.map({ $0.count <= 35 }) != false,
              codec.map({ $0.count <= 64 }) != false,
              channels.map({ (0...64).contains($0) }) != false,
              Self.isStableText(id),
              languageCode.map({ Self.isStableText($0) }) != false,
              kind.map({ Self.isStableText($0) }) != false,
              translationLanguageCode.map({ Self.isStableText($0) }) != false,
              codec.map({ Self.isStableText($0) }) != false,
              !Self.containsURL(id),
              !Self.containsURL(name) else {
            return false
        }
        return true
    }

    private static func stableComponent(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, isStableText(trimmed) else { return nil }
        return trimmed.lowercased()
    }

    private static func isStableText(_ value: String) -> Bool {
        guard !value.isEmpty, !containsURL(value) else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar)
                || CharacterSet(charactersIn: "-._:").contains(scalar)
        }
    }

    private static func containsURL(_ value: String) -> Bool {
        let lowered = value.lowercased()
        return lowered.contains("http://") || lowered.contains("https://")
    }
}
