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

/// Nom affiché d'une chaîne : **nom brut de la playlist, intact** — préfixe (`FR:`),
/// jetons de qualité (`HD`, `FHD`, `4K`, `SD`) et ponctuation sont conservés. Seule la
/// qualité du jeton le plus élevé est détectée, pour le badge ; le nom n'est plus modifié.
///
/// Le tri, la recherche, l'EPG, les identifiants et la lecture utilisent le nom brut —
/// cette fonction ne sert qu'à l'affichage (carte Direct, guide) et au badge.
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

    /// `(name:quality:)` — `name` est le nom brut, intact ; `quality` à `nil` quand aucun
    /// jeton n'est reconnu (pas de badge, jamais deviné). Aucun point de coupure
    /// invisible n'est inséré : le retour à la ligne est garanti par le conteneur
    /// (`.byWordWrapping` côté guide UIKit, wrap par mot côté SwiftUI) — un mot plus
    /// large que toute la ligne est le seul cas scindé, jamais un mot ordinaire.
    public static func make(raw: String) -> (name: String, quality: IPTVChannelDisplayQuality?) {
        (raw, quality(from: raw))
    }

    /// Qualité du jeton reconnu le plus élevé (mot entier, insensible à la casse) ;
    /// `nil` si aucun jeton.
    static func quality(from raw: String) -> IPTVChannelDisplayQuality? {
        let fullRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        let matches = tokenRegex.matches(in: raw, range: fullRange)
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
        return best
    }

    /// Retire les jetons de qualité reconnus (mot entier, insensible à la casse).
    /// Réservé aux **initiales** (`IPTVChannelInitials`) : le nom affiché, lui, est
    /// toujours le nom brut intact (`make(raw:)`).
    static func removingQualityTokens(_ raw: String) -> String {
        let fullRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        return tokenRegex.stringByReplacingMatches(in: raw, range: fullRange, withTemplate: "")
    }
}
