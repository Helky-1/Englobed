import Foundation

public struct ParsedStreamMeta: Hashable, Sendable {
    public var resolution: StreamResolution
    public var quality: StreamQuality
    public var encode: StreamEncode
    public var hdr: StreamHDR
    public var audio: Set<StreamAudio>
    public var channels: StreamChannels
    public var languages: Set<StreamLanguage>
    public var fileSize: Int64?
    public var releaseGroup: String?
    public var isCached: Bool

    public static let unknown = ParsedStreamMeta(
        resolution: .unknown,
        quality: .unknown,
        encode: .unknown,
        hdr: .none,
        audio: [],
        channels: .unknown,
        languages: [],
        fileSize: nil,
        releaseGroup: nil,
        isCached: false
    )

    public var badges: [String] {
        [resolution.badge, hdr.badge, quality.badge, encode.badge].compactMap { $0 }
    }

    public var audioBadges: [String] {
        StreamAudio.allCases.filter { audio.contains($0) }.map(\.badge)
    }

    public var languageBadges: [String] {
        StreamLanguage.allCases.filter { languages.contains($0) }.map(\.badge)
    }
}

public enum StreamResolution: Int, Comparable, Sendable {
    case unknown = 0
    case p240 = 240
    case p360 = 360
    case p480 = 480
    case p576 = 576
    case p720 = 720
    case p1080 = 1080
    case p1440 = 1440
    case p2160 = 2160

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badge: String? {
        switch self {
        case .unknown: nil
        case .p240: "240p"
        case .p360: "360p"
        case .p480: "480p"
        case .p576: "576p"
        case .p720: "720p"
        case .p1080: "1080p"
        case .p1440: "1440p"
        case .p2160: "4K"
        }
    }
}

public enum StreamQuality: Int, Comparable, Sendable {
    case unknown = 0
    case cam = 1
    case ts = 2
    case tc = 3
    case scr = 4
    case hdtv = 5
    case dvdRip = 6
    case hdRip = 7
    case webRip = 8
    case webDL = 9
    case bluray = 10
    case blurayRemux = 11

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badge: String? {
        switch self {
        case .unknown: nil
        case .cam: "CAM"
        case .ts: "TS"
        case .tc: "TC"
        case .scr: "SCR"
        case .hdtv: "HDTV"
        case .dvdRip: "DVDRip"
        case .hdRip: "HDRip"
        case .webRip: "WEBRip"
        case .webDL: "WEB-DL"
        case .bluray: "BluRay"
        case .blurayRemux: "REMUX"
        }
    }
}

public enum StreamEncode: Int, Comparable, Sendable {
    case unknown = 0
    case avc = 1
    case hevc = 2
    case av1 = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badge: String? {
        switch self {
        case .unknown: nil
        case .avc: "AVC"
        case .hevc: "HEVC"
        case .av1: "AV1"
        }
    }
}

public enum StreamHDR: Int, Comparable, Sendable {
    case none = 0
    case hdr = 1
    case hdr10Plus = 2
    case dolbyVision = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badge: String? {
        switch self {
        case .none: nil
        case .hdr: "HDR"
        case .hdr10Plus: "HDR10+"
        case .dolbyVision: "Dolby Vision"
        }
    }
}

public enum StreamTriage {
    public static func parse(_ text: String, videoSize: Int64? = nil) -> ParsedStreamMeta {
        let lowered = text.lowercased()
        return ParsedStreamMeta(
            resolution: parseResolution(lowered),
            quality: parseQuality(lowered),
            encode: parseEncode(lowered),
            hdr: parseHDR(lowered),
            audio: parseAudio(lowered),
            channels: parseChannels(lowered),
            languages: parseLanguages(lowered),
            fileSize: videoSize.flatMap { $0 > 0 ? $0 : nil } ?? parseFileSize(lowered),
            releaseGroup: parseReleaseGroup(text),
            isCached: parseIsCached(lowered)
        )
    }

    static func fields(for option: StreamOption) -> [String] {
        let stream = option.stream
        return [
            stream.behaviorHints?.filename,
            stream.title,
            stream.name,
            stream.description,
        ]
        .compactMap { $0 }
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    }

    public static func haystack(for option: StreamOption) -> String {
        fields(for: option).joined(separator: " ")
    }

    public static func meta(for option: StreamOption) -> ParsedStreamMeta {
        let parts = fields(for: option)
        let hintedSize = option.stream.behaviorHints?.videoSize
        var meta = parse(parts.joined(separator: " "), videoSize: hintedSize)
        var hdr: StreamHDR = .none
        var releaseGroup: String?
        for part in parts {
            hdr = max(hdr, parseHDR(part.lowercased()))
            if releaseGroup == nil, let group = parseReleaseGroup(part) {
                releaseGroup = group
            }
        }
        meta.hdr = hdr
        meta.releaseGroup = releaseGroup
        return meta
    }

    public static func compare(_ a: StreamOption, _ b: StreamOption) -> Bool {
        let aPlayable = a.isPlayableOnTV
        let bPlayable = b.isPlayableOnTV
        if aPlayable != bPlayable { return aPlayable && !bPlayable }

        let aMeta = meta(for: a)
        let bMeta = meta(for: b)
        if aMeta.resolution != bMeta.resolution { return aMeta.resolution > bMeta.resolution }
        if aMeta.quality != bMeta.quality { return aMeta.quality > bMeta.quality }
        if aMeta.encode != bMeta.encode { return aMeta.encode > bMeta.encode }
        if aMeta.hdr != bMeta.hdr { return aMeta.hdr > bMeta.hdr }
        return a.id < b.id
    }
}

extension Array where Element == StreamOption {
    public func sortedForTriage() -> [StreamOption] {
        sorted(by: StreamTriage.compare)
    }
}

extension StreamOption {
    public var parsedMeta: ParsedStreamMeta { StreamTriage.meta(for: self) }
}
