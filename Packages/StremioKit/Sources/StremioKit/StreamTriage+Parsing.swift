import Foundation

extension StreamTriage {
    static func parseResolution(_ text: String) -> StreamResolution {
        if contains(text, #"\b(2160p|4320p|4k|uhd)\b"#) { return .p2160 }
        if contains(text, #"\b(1440p|qhd)\b"#) { return .p1440 }
        if contains(text, #"\b(1080p|full[\s.\-_]?hd|fhd)\b"#) { return .p1080 }
        if contains(text, #"\b720p\b"#) { return .p720 }
        if contains(text, #"\b576p\b"#) { return .p576 }
        if contains(text, #"\b480p\b"#) { return .p480 }
        if contains(text, #"\b360p\b"#) { return .p360 }
        if contains(text, #"\b240p\b"#) { return .p240 }
        return .unknown
    }

    static func parseQuality(_ text: String) -> StreamQuality {
        if contains(text, #"\b(blu[\s.\-_]?ray[\s.\-_]?remux|bd[\s.\-_]?remux|remux)\b"#) {
            return .blurayRemux
        }
        if contains(text, #"\b(blu[\s.\-_]?ray|bdrip|brrip|bdmv|bdav)\b"#) { return .bluray }
        if contains(text, #"\b(web[\s.\-_]?dl|webdl)\b"#) { return .webDL }
        if contains(text, #"\b(web[\s.\-_]?rip|webrip)\b"#) { return .webRip }
        if contains(text, #"\b(hd[\s.\-_]?rip|hdrip)\b"#) { return .hdRip }
        if contains(text, #"\b(dvd[\s.\-_]?rip|dvdrip|dvd[\s.\-_]?remux)\b"#) { return .dvdRip }
        if contains(text, #"\bhdtv\b"#) { return .hdtv }
        if contains(text, #"\b(hd[\s.\-_]?cam|hdcam|camrip|cam)\b"#) { return .cam }
        if contains(text, #"\b(telecine|hd[\s.\-_]?tc|tc)\b"#) { return .tc }
        if contains(text, #"\b(telesync|hd[\s.\-_]?ts|hdts)\b"#)
            || contains(text, #"(?:^|[\s.\-_\[(])ts(?:$|[\s.\-_\])])"#) {
            return .ts
        }
        if contains(text, #"\b(screener|scr)\b"#) { return .scr }
        return .unknown
    }

    static func parseEncode(_ text: String) -> StreamEncode {
        if contains(text, #"\bav1\b"#) { return .av1 }
        if contains(text, #"\b(x265|h\.?265|hevc)\b"#) { return .hevc }
        if contains(text, #"\b(x264|h\.?264|avc)\b"#) { return .avc }
        return .unknown
    }

    static func parseHDR(_ text: String) -> StreamHDR {
        if contains(text, #"\b(dolby[\s.\-_]?vision|dovi)\b"#) { return .dolbyVision }
        if hasShortDolbyVision(text) { return .dolbyVision }
        if contains(text, #"hdr10\+"#) { return .hdr10Plus }
        if contains(text, #"\b(hdr10|hdr)\b"#) { return .hdr }
        return .none
    }

    static func parseAudio(_ text: String) -> Set<StreamAudio> {
        var audio: Set<StreamAudio> = []
        if contains(text, #"\batmos\b"#) { audio.insert(.atmos) }
        if contains(text, #"\btrue[\s.\-_]?hd\b"#) { audio.insert(.trueHD) }
        if contains(text, #"\bdts[\s.\-_]?hd\b"#) { audio.insert(.dtsHD) }
        if contains(text, #"\b(ddp|eac[\s.\-_]?3)\b"#)
            || contains(text, #"(?:^|[\s.\-_\[(])dd[\s.\-_]?\+(?:$|[\s.\-_\])])"#) {
            audio.insert(.ddPlus)
        }
        return audio
    }

    static func parseChannels(_ text: String) -> StreamChannels {
        if contains(text, #"(?<![A-Za-z0-9])7\.1(?![A-Za-z0-9]|\.\d)"#) { return .p71 }
        if contains(text, #"(?<![A-Za-z0-9])5\.1(?![A-Za-z0-9]|\.\d)"#) { return .p51 }
        return .unknown
    }

    static func parseLanguages(_ text: String) -> Set<StreamLanguage> {
        var languages: Set<StreamLanguage> = []
        if contains(text, #"\bvff\b"#) { languages.insert(.vff) }
        if contains(text, #"\bvfq\b"#) { languages.insert(.vfq) }
        if contains(text, #"\bvf\b"#) { languages.insert(.vf) }
        if contains(text, #"\bmulti\b"#) { languages.insert(.multi) }
        if contains(text, #"\bvostfr\b"#) { languages.insert(.vostfr) }
        return languages
    }

    static func parseFileSize(_ text: String) -> Int64? {
        let pattern = #"([0-9]+(?:[\.,][0-9]+)?)\s*(kib|mib|gib|tib|kb|mb|gb|tb|ko|mo|go|to|b)\b"#
        guard let number = firstCapture(text, pattern, group: 1),
              let unit = firstCapture(text, pattern, group: 2),
              let value = Double(number.replacingOccurrences(of: ",", with: ".")),
              value > 0
        else { return nil }
        let (base, power): (Double, Int)
        switch unit {
        case "b": (base, power) = (1, 0)
        case "kb": (base, power) = (1000, 1)
        case "mb": (base, power) = (1000, 2)
        case "gb": (base, power) = (1000, 3)
        case "tb": (base, power) = (1000, 4)
        case "ko", "kib": (base, power) = (1024, 1)
        case "mo", "mib": (base, power) = (1024, 2)
        case "go", "gib": (base, power) = (1024, 3)
        case "to", "tib": (base, power) = (1024, 4)
        default: return nil
        }
        let bytes = value * pow(base, Double(power))
        guard bytes.isFinite, bytes <= Double(Int64.max) else { return nil }
        return Int64(bytes.rounded())
    }

    static func parseIsCached(_ text: String) -> Bool {
        if contains(
            text,
            #"\b(not[\s.\-_]?cached|non[\s.\-_]?cached|pas[\s.\-_]?en[\s.\-_]?cache|non[\s.\-_]?en[\s.\-_]?cache)\b"#
        ) {
            return false
        }
        return contains(text, #"\b(cached|en cache)\b"#)
    }

    static func parseReleaseGroup(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.replacingOccurrences(
            of: #"\.(mkv|mp4|avi|ts)$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        guard hasTechnicalContext(cleaned.lowercased()) else { return nil }
        if let group = firstCapture(cleaned, #"^\[([A-Za-z0-9]{2,32})\]"#) { return group }
        if let group = firstCapture(cleaned, #"\[([A-Za-z0-9]{2,32})\]$"#) { return group }
        return firstCapture(cleaned, #"-([A-Za-z0-9]{2,32})$"#)
    }

    static func contains(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func hasShortDolbyVision(_ text: String) -> Bool {
        guard let dv = text.range(of: #"\bdv\b"#, options: .regularExpression),
              let technical = text.range(
                of: #"\b(2160p|4320p|4k|uhd|1440p|1080p|720p|fhd|remux|blu[\s.\-_]?ray|web[\s.\-_]?dl|web[\s.\-_]?rip|hevc|x265|h\.?265|av1|x264|h\.?264|avc)\b"#,
                options: .regularExpression
              )
        else { return false }
        return dv.lowerBound > technical.lowerBound
    }

    private static func hasTechnicalContext(_ text: String) -> Bool {
        parseResolution(text) != .unknown
            || parseQuality(text) != .unknown
            || parseEncode(text) != .unknown
            || contains(text, #"hdr10\+"#)
            || contains(text, #"\b(hdr10|hdr|dolby[\s.\-_]?vision|dovi)\b"#)
    }

    private static func firstCapture(_ text: String, _ pattern: String, group: Int = 1) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
              ),
              match.numberOfRanges > group,
              let range = Range(match.range(at: group), in: text)
        else { return nil }
        return String(text[range])
    }
}
