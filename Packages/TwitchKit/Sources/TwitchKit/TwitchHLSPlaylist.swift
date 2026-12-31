import Foundation

/// Une variante vidéo (ou audio-only) d’un master HLS Twitch.
public struct TwitchStreamQuality: Identifiable, Hashable, Sendable {
    public let id: String
    /// Libellé brut issu du playlist (`1080p60`, `1440p60 (source)`, …).
    public let label: String
    public let height: Int?
    public let width: Int?
    public let frameRate: Double?
    public let bandwidth: Int?
    /// URL du media playlist ; `nil` pour Auto (master).
    public let playlistURL: URL?
    public let isSource: Bool
    public let isAudioOnly: Bool
    public let isAuto: Bool

    public init(
        id: String,
        label: String,
        height: Int? = nil,
        width: Int? = nil,
        frameRate: Double? = nil,
        bandwidth: Int? = nil,
        playlistURL: URL? = nil,
        isSource: Bool = false,
        isAudioOnly: Bool = false,
        isAuto: Bool = false
    ) {
        self.id = id
        self.label = label
        self.height = height
        self.width = width
        self.frameRate = frameRate
        self.bandwidth = bandwidth
        self.playlistURL = playlistURL
        self.isSource = isSource
        self.isAudioOnly = isAudioOnly
        self.isAuto = isAuto
    }

    public static let auto = TwitchStreamQuality(
        id: "auto",
        label: "Auto",
        isAuto: true
    )

    /// Libellé court pour la barre du player (`1440p`, `1080p60`, `Auto`).
    public var shortLabel: String {
        if isAuto { return "Auto" }
        if isAudioOnly { return "Audio" }
        if let height {
            if let frameRate, frameRate >= 50 {
                return "\(height)p\(Int(frameRate.rounded()))"
            }
            return "\(height)p"
        }
        if isSource { return "Source" }
        return label
    }
}

/// Origine du master HLS résolu.
public enum TwitchPlaybackDelivery: String, Sendable, Equatable {
    /// Proxy community (cible sans pubs stitchées).
    case communityProxy
    /// VOD CDN `index-dvr` en retard (~32 s) — anti-pub type Xtra experimental.
    case vodDelay
    /// Usher officiel — pubs stitchées possibles jusqu’à détection / bascule.
    case usher
}

/// Ancienne préférence conservée pour compatibilité ; la résolution reste proxy-only.
public enum TwitchAdProtectionMode: String, Sendable, CaseIterable, Equatable {
    /// Valeur historique `delay`, sans fallback VOD-delay.
    case delay
    /// Valeur historique `mute`, sans fallback direct avec moniteur.
    case mute
    /// Valeur historique `off`, sans fallback Usher.
    case off

    /// Indicateur historique de la préférence `delay`.
    public var prefersVodDelay: Bool { self == .delay }

    /// Indicateur historique des préférences `delay` et `mute`.
    public var monitorsAds: Bool { self == .delay || self == .mute }
}

/// Master HLS résolu + ladder de qualités (source / 1440p / 1080p / …).
public struct TwitchPlaybackOffer: Sendable {
    public let masterURL: URL
    public let qualities: [TwitchStreamQuality]
    /// Cache de la plus haute hauteur (évite de rescanner si déjà connu au resolve).
    public let maxVideoHeight: Int?
    public let delivery: TwitchPlaybackDelivery
    /// Headers à propager à AVPlayer pour ce master.
    public let httpHeaders: [String: String]

    public init(
        masterURL: URL,
        qualities: [TwitchStreamQuality],
        maxVideoHeight: Int? = nil,
        delivery: TwitchPlaybackDelivery = .communityProxy,
        httpHeaders: [String: String] = TwitchAdFreePlaylistResolver.streamHeaders
    ) {
        self.masterURL = masterURL
        self.qualities = qualities
        self.maxVideoHeight = maxVideoHeight
            ?? qualities.filter { !$0.isAudioOnly }.compactMap(\.height).max()
        self.delivery = delivery
        self.httpHeaders = httpHeaders
    }

    /// Auto + variantes, audio-only en bas.
    public var menuQualities: [TwitchStreamQuality] {
        [TwitchStreamQuality.auto] + qualities
    }

    /// Enhanced Broadcasting (1440p+) présent dans le ladder.
    public var has1440p: Bool { (maxVideoHeight ?? 0) >= 1440 }

    /// Qualité vidéo la plus haute (hors audio), typiquement source / 1440p.
    public var bestVideoQuality: TwitchStreamQuality? {
        qualities.first(where: { !$0.isAudioOnly })
    }

    public var mayContainAds: Bool { delivery == .usher }

    /// Retard cible si `delivery == .vodDelay`.
    public var vodDelayOffsetSeconds: TimeInterval? {
        delivery == .vodDelay ? TwitchLiveVodResolver.targetOffsetSeconds : nil
    }
}

/// Parse un master HLS Twitch (`#EXT-X-STREAM-INF` + `#EXT-X-MEDIA`).
public enum TwitchHLSMasterParser {
    /// Plus haute résolution vidéo du master (ignore audio-only).
    public static func maxVideoHeight(body: String, masterURL: URL) -> Int? {
        parse(body: body, masterURL: masterURL)
            .filter { !$0.isAudioOnly }
            .compactMap(\.height)
            .max()
    }

    public static func parse(body: String, masterURL: URL) -> [TwitchStreamQuality] {
        let lines = body
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var mediaNames: [String: String] = [:]
        var pendingInf: StreamInf?
        var variants: [TwitchStreamQuality] = []
        var seen = Set<String>()

        for line in lines {
            if line.hasPrefix("#EXT-X-MEDIA:") {
                let attrs = attributes(from: String(line.dropFirst("#EXT-X-MEDIA:".count)))
                let type = (attrs["TYPE"] ?? "").uppercased()
                guard type == "VIDEO" || type == "AUDIO" else { continue }
                let group = attrs["GROUP-ID"] ?? ""
                let name = attrs["NAME"] ?? group
                if !group.isEmpty { mediaNames[group] = name }
                continue
            }

            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                pendingInf = StreamInf(attributes: attributes(from: String(line.dropFirst("#EXT-X-STREAM-INF:".count))))
                continue
            }

            if line.hasPrefix("#") {
                pendingInf = nil
                continue
            }

            guard let inf = pendingInf else { continue }
            pendingInf = nil
            guard let url = resolveURL(line, against: masterURL) else { continue }

            let group = inf.videoGroup ?? inf.audioGroup ?? ""
            let mediaName = mediaNames[group]
            let quality = makeQuality(inf: inf, mediaName: mediaName, group: group, url: url)
            guard seen.insert(quality.id).inserted else { continue }
            variants.append(quality)
        }

        return sort(variants)
    }

    private struct StreamInf {
        var bandwidth: Int?
        var width: Int?
        var height: Int?
        var frameRate: Double?
        var videoGroup: String?
        var audioGroup: String?
        var codecs: String?

        init(attributes attrs: [String: String]) {
            bandwidth = attrs["BANDWIDTH"].flatMap(Int.init) ?? attrs["AVERAGE-BANDWIDTH"].flatMap(Int.init)
            if let resolution = attrs["RESOLUTION"] {
                let parts = resolution.split(separator: "x")
                if parts.count == 2 {
                    width = Int(parts[0])
                    height = Int(parts[1])
                }
            }
            frameRate = attrs["FRAME-RATE"].flatMap(Double.init)
            videoGroup = attrs["VIDEO"]
            audioGroup = attrs["AUDIO"]
            codecs = attrs["CODECS"]
        }
    }

    private static func makeQuality(
        inf: StreamInf,
        mediaName: String?,
        group: String,
        url: URL
    ) -> TwitchStreamQuality {
        let rawName = mediaName ?? group
        let lowered = rawName.lowercased()
        let audioOnly = lowered.contains("audio")
            || group.lowercased().contains("audio")
            || (inf.height == nil && inf.width == nil && (inf.codecs?.contains("avc") != true))
        let source = lowered.contains("source")
            || group.lowercased() == "chunked"
            || lowered.contains("chunked")
        let height = inf.height ?? height(from: rawName) ?? height(from: group)
        let frameRate = inf.frameRate ?? frameRate(from: rawName) ?? frameRate(from: group)
        let label = displayLabel(
            mediaName: mediaName,
            group: group,
            height: height,
            frameRate: frameRate,
            source: source,
            audioOnly: audioOnly
        )
        let id: String
        if audioOnly {
            id = "audio"
        } else if source {
            id = "source"
        } else if let height {
            id = frameRate.map { "h\(height)p\(Int($0.rounded()))" } ?? "h\(height)"
        } else {
            id = group.isEmpty ? label.lowercased() : group.lowercased()
        }
        return TwitchStreamQuality(
            id: id,
            label: label,
            height: height,
            width: inf.width,
            frameRate: frameRate,
            bandwidth: inf.bandwidth,
            playlistURL: url,
            isSource: source && !audioOnly,
            isAudioOnly: audioOnly
        )
    }

    private static func displayLabel(
        mediaName: String?,
        group: String,
        height: Int?,
        frameRate: Double?,
        source: Bool,
        audioOnly: Bool
    ) -> String {
        if audioOnly { return "Audio only" }
        if let mediaName, !mediaName.isEmpty {
            return mediaName
                .replacingOccurrences(of: " (source)", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "(source)", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespaces)
                + (source ? " (source)" : "")
        }
        if let height {
            let base: String
            if let frameRate, frameRate >= 50 {
                base = "\(height)p\(Int(frameRate.rounded()))"
            } else {
                base = "\(height)p"
            }
            return source ? "\(base) (source)" : base
        }
        if source { return "Source" }
        return group.isEmpty ? "Video" : group
    }

    private static func sort(_ qualities: [TwitchStreamQuality]) -> [TwitchStreamQuality] {
        qualities.sorted { a, b in
            if a.isAudioOnly != b.isAudioOnly { return !a.isAudioOnly }
            let ah = a.height ?? (a.isSource ? Int.max : 0)
            let bh = b.height ?? (b.isSource ? Int.max : 0)
            if ah != bh { return ah > bh }
            let af = a.frameRate ?? 0
            let bf = b.frameRate ?? 0
            if af != bf { return af > bf }
            return (a.bandwidth ?? 0) > (b.bandwidth ?? 0)
        }
    }

    private static func height(from text: String) -> Int? {
        let pattern = #/(?<h>\d{3,4})p/#
        guard let match = text.lowercased().firstMatch(of: pattern) else { return nil }
        return Int(match.output.h)
    }

    private static func frameRate(from text: String) -> Double? {
        let pattern = #/\d{3,4}p(?<fps>\d{2,3})/#
        guard let match = text.lowercased().firstMatch(of: pattern) else { return nil }
        return Double(match.output.fps)
    }

    private static func resolveURL(_ raw: String, against master: URL) -> URL? {
        if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
        return URL(string: raw, relativeTo: master)?.absoluteURL
    }

    private static func attributes(from line: String) -> [String: String] {
        var result: [String: String] = [:]
        var index = line.startIndex
        while index < line.endIndex {
            while index < line.endIndex, line[index] == "," || line[index].isWhitespace {
                index = line.index(after: index)
            }
            guard index < line.endIndex else { break }
            guard let eq = line[index...].firstIndex(of: "=") else { break }
            let key = String(line[index..<eq])
            var valueStart = line.index(after: eq)
            let value: String
            if valueStart < line.endIndex, line[valueStart] == "\"" {
                valueStart = line.index(after: valueStart)
                if let end = line[valueStart...].firstIndex(of: "\"") {
                    value = String(line[valueStart..<end])
                    index = line.index(after: end)
                } else {
                    value = String(line[valueStart...])
                    index = line.endIndex
                }
            } else {
                if let comma = line[valueStart...].firstIndex(of: ",") {
                    value = String(line[valueStart..<comma])
                    index = comma
                } else {
                    value = String(line[valueStart...])
                    index = line.endIndex
                }
            }
            result[key] = value
        }
        return result
    }
}

/// Préférence de qualité Twitch persistée (hauteur cible, max, auto, audio).
public enum TwitchQualityPreference: Sendable {
    public static let storageKey = "englobed.twitchQuality"

    case auto
    case max
    case height(Int)
    case audio

    public var storageValue: String {
        switch self {
        case .auto: return "auto"
        case .max: return "max"
        case .height(let value): return "h\(value)"
        case .audio: return "audio"
        }
    }

    public static func load(defaults: UserDefaults = .standard) -> TwitchQualityPreference {
        parse(defaults.string(forKey: storageKey))
    }

    public static func save(_ preference: TwitchQualityPreference, defaults: UserDefaults = .standard) {
        defaults.set(preference.storageValue, forKey: storageKey)
    }

    public static func save(quality: TwitchStreamQuality, defaults: UserDefaults = .standard) {
        save(from(quality: quality), defaults: defaults)
    }

    public static func from(quality: TwitchStreamQuality) -> TwitchQualityPreference {
        if quality.isAuto { return .auto }
        if quality.isAudioOnly { return .audio }
        if quality.isSource { return .max }
        if let height = quality.height { return .height(height) }
        return .max
    }

    public static func parse(_ raw: String?) -> TwitchQualityPreference {
        guard let raw, !raw.isEmpty else { return .max }
        switch raw {
        case "auto": return .auto
        case "max", "source": return .max
        case "audio", "audio_only": return .audio
        default:
            if raw.hasPrefix("h"), let height = Int(raw.dropFirst()) { return .height(height) }
            if let height = Int(raw) { return .height(height) }
            return .max
        }
    }

    /// Choisit l’URL + id à ouvrir pour un offer donné.
    /// `.max` prend la plus haute variante (1440p inclus dès qu’elle est dans le ladder).
    public func pick(from offer: TwitchPlaybackOffer) -> (qualityID: String, url: URL) {
        let variants = offer.qualities
        switch self {
        case .auto:
            return (TwitchStreamQuality.auto.id, offer.masterURL)
        case .audio:
            if let audio = variants.first(where: \.isAudioOnly), let url = audio.playlistURL {
                return (audio.id, url)
            }
            return (TwitchStreamQuality.auto.id, offer.masterURL)
        case .max:
            if let best = offer.bestVideoQuality, let url = best.playlistURL {
                return (best.id, url)
            }
            return (TwitchStreamQuality.auto.id, offer.masterURL)
        case .height(let wanted):
            let video = variants.filter { !$0.isAudioOnly }
            if let exact = video.first(where: { $0.height == wanted }), let url = exact.playlistURL {
                return (exact.id, url)
            }
            // Plus haute qualité qui ne dépasse pas la préférence (ladder déjà triée desc).
            if let below = video.first(where: { ($0.height ?? 0) <= wanted }), let url = below.playlistURL {
                return (below.id, url)
            }
            // Tout est au-dessus : prendre la plus basse dispo plutôt que forcer le max.
            if let lowest = video.last, let url = lowest.playlistURL {
                return (lowest.id, url)
            }
            return (TwitchStreamQuality.auto.id, offer.masterURL)
        }
    }
}
