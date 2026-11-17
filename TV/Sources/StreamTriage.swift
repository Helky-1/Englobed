import Foundation
import StremioKit

/// Meta extraite des libellés addon (pas de bitrate inventé).
struct ParsedStreamMeta: Hashable, Sendable {
    var resolution: StreamResolution
    var quality: StreamQuality
    var encode: StreamEncode
    var hdr: StreamHDR

    static let unknown = ParsedStreamMeta(
        resolution: .unknown, quality: .unknown, encode: .unknown, hdr: .none
    )

    /// Badges compacts pour la VersionCard (uniquement si connus).
    var badges: [String] {
        var list: [String] = []
        if let label = resolution.badge { list.append(label) }
        if let label = quality.badge { list.append(label) }
        if let label = encode.badge { list.append(label) }
        if let label = hdr.badge { list.append(label) }
        return list
    }
}

enum StreamResolution: Int, Comparable, Sendable {
    case unknown = 0
    case p240 = 240
    case p360 = 360
    case p480 = 480
    case p576 = 576
    case p720 = 720
    case p1080 = 1080
    case p1440 = 1440
    case p2160 = 2160

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var badge: String? {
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

enum StreamQuality: Int, Comparable, Sendable {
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

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var badge: String? {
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

enum StreamEncode: Int, Comparable, Sendable {
    case unknown = 0
    case avc = 1
    case hevc = 2
    case av1 = 3

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var badge: String? {
        switch self {
        case .unknown: nil
        case .avc: "AVC"
        case .hevc: "HEVC"
        case .av1: "AV1"
        }
    }
}

enum StreamHDR: Int, Comparable, Sendable {
    case none = 0
    case hdr = 1
    case dolbyVision = 2

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var badge: String? {
        switch self {
        case .none: nil
        case .hdr: "HDR"
        case .dolbyVision: "DV"
        }
    }
}

enum StreamTriage {
    /// Parse filename / display label (case-insensitive).
    static func parse(_ text: String) -> ParsedStreamMeta {
        let s = text.lowercased()
        return ParsedStreamMeta(
            resolution: parseResolution(s),
            quality: parseQuality(s),
            encode: parseEncode(s),
            hdr: parseHDR(s)
        )
    }

    /// Texte à parser pour une option : filename, sinon displayLabel (+ title/name au besoin).
    static func haystack(for option: StreamOption) -> String {
        let stream = option.stream
        if let filename = stream.behaviorHints?.filename, !filename.isEmpty {
            return filename
        }
        var parts = [stream.displayLabel]
        if let title = stream.title, !title.isEmpty { parts.append(title) }
        if let name = stream.name, !name.isEmpty { parts.append(name) }
        if let description = stream.description, !description.isEmpty { parts.append(description) }
        return parts.joined(separator: " ")
    }

    static func meta(for option: StreamOption) -> ParsedStreamMeta {
        parse(haystack(for: option))
    }

    /// Stack : jouable → résolution → qualité → encode → HDR → id.
    static func compare(_ a: StreamOption, _ b: StreamOption) -> Bool {
        let ap = a.isPlayableOnTV
        let bp = b.isPlayableOnTV
        if ap != bp { return ap && !bp }

        let am = meta(for: a)
        let bm = meta(for: b)
        if am.resolution != bm.resolution { return am.resolution > bm.resolution }
        if am.quality != bm.quality { return am.quality > bm.quality }
        if am.encode != bm.encode { return am.encode > bm.encode }
        if am.hdr != bm.hdr { return am.hdr > bm.hdr }
        return a.id < b.id
    }

    // MARK: - Parsers

    private static func parseResolution(_ s: String) -> StreamResolution {
        if contains(s, #"\b(2160p|4320p|4k|uhd)\b"#) { return .p2160 }
        if contains(s, #"\b(1440p|qhd)\b"#) { return .p1440 }
        if contains(s, #"\b(1080p|full[\s.\-_]?hd|fhd)\b"#) { return .p1080 }
        if contains(s, #"\b720p\b"#) { return .p720 }
        if contains(s, #"\b576p\b"#) { return .p576 }
        if contains(s, #"\b480p\b"#) { return .p480 }
        if contains(s, #"\b360p\b"#) { return .p360 }
        if contains(s, #"\b240p\b"#) { return .p240 }
        return .unknown
    }

    private static func parseQuality(_ s: String) -> StreamQuality {
        if contains(s, #"\b(blu[\s.\-_]?ray[\s.\-_]?remux|bd[\s.\-_]?remux|remux)\b"#) { return .blurayRemux }
        if contains(s, #"\b(blu[\s.\-_]?ray|bdrip|brrip|bdmv|bdav)\b"#) { return .bluray }
        if contains(s, #"\b(web[\s.\-_]?dl|webdl)\b"#) { return .webDL }
        if contains(s, #"\b(web[\s.\-_]?rip|webrip)\b"#) { return .webRip }
        if contains(s, #"\b(hd[\s.\-_]?rip|hdrip)\b"#) { return .hdRip }
        if contains(s, #"\b(dvd[\s.\-_]?rip|dvdrip|dvd[\s.\-_]?remux)\b"#) { return .dvdRip }
        if contains(s, #"\bhdtv\b"#) { return .hdtv }
        if contains(s, #"\b(hd[\s.\-_]?cam|hdcam|camrip|cam)\b"#) { return .cam }
        if contains(s, #"\b(telecine|hd[\s.\-_]?tc|tc)\b"#) { return .tc }
        if contains(s, #"\b(telesync|hd[\s.\-_]?ts|hdts)\b"#) || contains(s, #"(?:^|[\s.\-_\[(])ts(?:$|[\s.\-_\])])"#) {
            return .ts
        }
        if contains(s, #"\b(screener|scr)\b"#) { return .scr }
        return .unknown
    }

    private static func parseEncode(_ s: String) -> StreamEncode {
        if contains(s, #"\bav1\b"#) { return .av1 }
        if contains(s, #"\b(x265|h\.?265|hevc)\b"#) { return .hevc }
        if contains(s, #"\b(x264|h\.?264|avc)\b"#) { return .avc }
        return .unknown
    }

    private static func parseHDR(_ s: String) -> StreamHDR {
        if contains(s, #"\b(dolby[\s.\-_]?vision|dovi|dv)\b"#) { return .dolbyVision }
        if contains(s, #"\b(hdr10\+?|hdr)\b"#) { return .hdr }
        return .none
    }

    private static func contains(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}

extension Array where Element == StreamOption {
    func sortedForTriage() -> [StreamOption] {
        sorted(by: StreamTriage.compare)
    }
}

extension StreamOption {
    var parsedMeta: ParsedStreamMeta { StreamTriage.meta(for: self) }
}
