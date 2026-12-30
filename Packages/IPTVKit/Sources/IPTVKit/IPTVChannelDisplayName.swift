import Foundation

/// Qualité déduite des jetons présents dans le nom de chaîne — jamais devinée,
/// jamais détectée en ouvrant un flux (les connexions IPTV sont limitées).
public enum IPTVChannelDisplayQuality: String, Sendable, Equatable, Hashable, CaseIterable {
    case fourK = "4K"
    case fhd = "FHD"
    case hd = "HD"
    case sd = "SD"

    fileprivate var rank: Int {
        switch self {
        case .sd: return 0
        case .hd: return 1
        case .fhd: return 2
        case .fourK: return 3
        }
    }
}

/// Nom affiché d'une chaîne : nom brut dont on retire les seuls jetons de qualité
/// reconnus (mot entier, insensible à la casse), plus la qualité du jeton le plus élevé.
///
/// Le tri, la recherche, l'EPG, les identifiants et la lecture continuent d'utiliser
/// le nom brut — cette fonction ne sert qu'à l'affichage (carte Direct, guide).
/// Ne pas confondre avec `IPTVChannelNameNormalizer.normalize` (jointure EPG).
public enum IPTVChannelDisplayName {
    /// Jeton normalisé (majuscules, espaces collapsés) → qualité.
    private static let qualityByToken: [String: IPTVChannelDisplayQuality] = [
        "4K": .fourK, "UHD": .fourK, "2160P": .fourK,
        "FHD": .fhd, "FULL HD": .fhd, "1080P": .fhd,
        "HD": .hd, "720P": .hd,
        "SD": .sd, "576P": .sd, "480P": .sd,
    ]

    /// Mot entier : `\b` ICU ne matche pas un jeton collé à un mot (`HD1`, `M6HD`, `UHD`).
    /// Alternatives triées de la plus longue à la plus courte.
    private static let tokenRegex: NSRegularExpression = {
        let alternatives = [
            #"Full\s+HD"#, "2160p", "1080p", "720p", "576p", "480p",
            "FHD", "UHD", "4K", "HD", "SD",
        ]
        let pattern = "\\b(?:" + alternatives.joined(separator: "|") + ")\\b"
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    /// Crochets / parenthèses / accolades devenus vides après retrait des jetons.
    private static let emptyBracketsRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: #"\(\s*\)|\[\s*\]|\{\s*\}"#)
    }()

    /// Espaces collés aux crochets après un retrait (`[HEVC ]` → `[HEVC]`).
    private static let bracketSpacingRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: #"([\(\[\{])\s+|\s+([\)\]\}])"#)
    }()

    /// `(name:quality:)` — `quality` à `nil` quand aucun jeton n'est reconnu (pas de badge).
    /// Si le retrait vide le nom, on renvoie le nom brut (le badge reste : il était détecté).
    ///
    /// Le nom renvoyé est **display-only** : des points d'arrêt invisibles (zero-width
    /// space) y sont insérés dans les mots trop longs pour garantir le retour à la
    /// ligne dans les conteneurs les plus étroits (menu 320 pt, carte, colonne du
    /// guide) — un mot insécable plus large que son conteneur déborderait
    /// horizontalement et chevaucherait l'interface. Le nom brut n'est jamais modifié.
    public static func make(raw: String) -> (name: String, quality: IPTVChannelDisplayQuality?) {
        let (name, quality) = displayNameAndQuality(raw: raw)
        return (softBreakingLongWords(name), quality)
    }

    private static func displayNameAndQuality(raw: String) -> (name: String, quality: IPTVChannelDisplayQuality?) {
        let fullRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        let matches = tokenRegex.matches(in: raw, range: fullRange)
        guard !matches.isEmpty else { return (raw, nil) }

        var best: IPTVChannelDisplayQuality?
        for match in matches {
            guard let range = Range(match.range, in: raw) else { continue }
            let token = raw[range]
                .uppercased()
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
            guard let quality = qualityByToken[token] else { continue }
            if let current = best, quality.rank <= current.rank { continue }
            best = quality
        }
        guard let quality = best else { return (raw, nil) }

        var name = tokenRegex.stringByReplacingMatches(
            in: raw,
            range: fullRange,
            withTemplate: ""
        )
        // Crochets vides par le retrait — répété jusqu’à point fixe (imbrication).
        while true {
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            let cleaned = emptyBracketsRegex.stringByReplacingMatches(
                in: name,
                range: range,
                withTemplate: ""
            )
            if cleaned == name { break }
            name = cleaned
        }
        let spacingRange = NSRange(name.startIndex..<name.endIndex, in: name)
        name = bracketSpacingRegex.stringByReplacingMatches(
            in: name,
            range: spacingRange,
            withTemplate: "$1$2"
        )
        name = name
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        if name.isEmpty { return (raw, quality) }
        return (name, quality)
    }

    // MARK: - Points d'arrêt invisibles (mots trop longs)

    /// Zero-width space (U+200B) — invisible, inaudible pour VoiceOver, mais offre
    /// une opportunité de retour à la ligne (UAX #14) à SwiftUI comme à UIKit.
    public static let softBreakCharacter: Character = "\u{200B}"

    /// Longueur maximale d'un segment insécable du nom affiché. 10 graphèmes
    /// tiennent dans le conteneur le plus étroit (menu : ~288 pt de texte à 27 pt,
    /// même avec des capitales larges ~1 em), donc chaque segment passe à la ligne
    /// au lieu de déborder. En deçà, les mots usuels ne sont jamais touchés.
    public static let maxUnbreakableSegmentLength = 10

    /// Insère des points d'arrêt invisibles dans les mots plus longs que
    /// `maxUnbreakableSegmentLength`, **par graphème** (jamais au milieu d'un
    /// emoji à plusieurs scalaires). Idempotent : un point d'arrêt déjà présent
    /// est conservé et réinitialise le compteur.
    public static func softBreakingLongWords(_ text: String) -> String {
        guard text.count > maxUnbreakableSegmentLength else { return text }
        var result = ""
        result.reserveCapacity(text.count + text.count / maxUnbreakableSegmentLength)
        var segmentLength = 0
        for character in text {
            if character == softBreakCharacter {
                result.append(character)
                segmentLength = 0
                continue
            }
            if character.isWhitespace {
                result.append(character)
                segmentLength = 0
                continue
            }
            if segmentLength == maxUnbreakableSegmentLength {
                result.append(softBreakCharacter)
                segmentLength = 0
            }
            result.append(character)
            segmentLength += 1
        }
        return result
    }

    /// Retire les points d'arrêt invisibles — initiales, comparaisons, logs.
    /// `removingSoftBreaks(softBreakingLongWords(text)) == text`.
    public static func removingSoftBreaks(_ text: String) -> String {
        text.replacingOccurrences(of: String(softBreakCharacter), with: "")
    }
}
