import Foundation

/// Personne (cast) affichée sur une fiche — données optionnelles provenant de meta/TMDB.
struct Person: Decodable, Hashable, Identifiable {
    var id: String
    var name: String?
    var role: String?
    var type: String?
    var primaryImageTag: String?
}

/// Métadonnées de version (binge group, label, etc.) portées par les bridges Stremio.
struct SourceMetadata: Hashable {
    var id: String?
    var name: String?
    var description: String?
    var ytId: String?
    var bingeGroup: String?
    var release: String?
    var filename: String?
    var size: Int64?
    var releaseGroup: String?
    var resolution: String?
}

/// Piste audio / sous-titre associée à une source.
struct MediaStream: Hashable {
    var type: String?
    var index: Int?
    var displayTitle: String?
    var title: String?
    var language: String?
    var codec: String?
    var isExternal: Bool?
    var isForced: Bool?
    var isDefault: Bool?
    var isHearingImpaired: Bool?
    var deliveryUrl: String?
}

/// Source de lecture (URL http(s) Stremio / IPTV / Twitch).
struct MediaSource: Identifiable, Hashable {
    var id: String
    var name: String?
    var path: String?
    var size: Int64?
    var container: String?
    var requiredHttpHeaders: [String: String]?
    var isInfiniteStream: Bool?
    var mediaStreams: [MediaStream]?
    /// Extra Stremio (bingeGroup, filename, release…) — hors champs `MediaSource` de base.
    var extra: SourceMetadata?

    var ownId: String { extra?.id ?? id }
    var label: String { extra?.name ?? name ?? L("Version") }

    init(
        id: String,
        name: String? = nil,
        path: String? = nil,
        size: Int64? = nil,
        container: String? = nil,
        requiredHttpHeaders: [String: String]? = nil,
        isInfiniteStream: Bool? = nil,
        mediaStreams: [MediaStream]? = nil,
        extra: SourceMetadata? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.size = size
        self.container = container
        self.requiredHttpHeaders = requiredHttpHeaders
        self.isInfiniteStream = isInfiniteStream
        self.mediaStreams = mediaStreams
        self.extra = extra
    }
}

/// Segment skippable (intro, générique…) — chapitres fichier et/ou IntroDB.
struct MediaSegment: Hashable, Identifiable {
    var type: String
    var startTicks: Int64
    var endTicks: Int64

    var id: String { "\(type):\(startTicks)" }
    var start: Double { Double(startTicks) / 10_000_000 }
    var end: Double { Double(endTicks) / 10_000_000 }

    init(type: String, start: Double, end: Double) {
        self.type = type
        startTicks = Int64(start * 10_000_000)
        endTicks = Int64(end * 10_000_000)
    }

    private static let kinds: [(String, String)] = [
        ("Intro", #"^(op|opening|opening (credits|song|theme)|title sequence|main titles?)$"#),
        ("Outro", #"^(ed|ending|ending (credits|song|theme)|end credits|credits|closing credits|outro)$"#),
        ("Recap", #"^(recap|previously|previously on)$"#),
        ("Preview", #"^(preview|next episode preview|next episode|next time)$"#),
    ]
    private static let looseIntro = #"^(intro|introduction)$"#
    private static let namedMax: Double = 180

    private static func plain(_ title: String) -> String {
        title.lowercased()
            .replacingOccurrences(of: #"[^a-z]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func names(_ title: String, _ pattern: String) -> Bool {
        let lead = title.components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 '’").inverted).first ?? title
        return [plain(title), plain(lead)].contains { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    private static func kind(_ title: String) -> String? {
        kinds.first { names(title, $0.1) }?.0
    }

    /// Segments nommés par les chapitres du fichier.
    static func named(chapters: [(title: String, start: Double)], duration: Double) -> [MediaSegment] {
        let sorted = chapters.sorted { $0.start < $1.start }
        let hasOpening = sorted.contains { kind($0.title) == "Intro" }
        return sorted.enumerated().compactMap { index, chapter in
            let type = kind(chapter.title) ?? (!hasOpening && names(chapter.title, looseIntro) ? "Intro" : nil)
            let end = index + 1 < sorted.count ? sorted[index + 1].start : duration
            guard let type, end > chapter.start else { return nil }
            if type != "Outro" && end - chapter.start > namedMax { return nil }
            return MediaSegment(type: type, start: chapter.start, end: end)
        }
    }
}
