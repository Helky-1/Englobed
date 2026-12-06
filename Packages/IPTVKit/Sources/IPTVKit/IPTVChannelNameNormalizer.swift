import Foundation

/// Normalisation déterministe des noms de chaînes pour jointure EPG (sans locale `.current`).
public enum IPTVChannelNameNormalizer {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// Suffixes qualité / techniques retirés (tokens entiers). `+1` est conservé (timeshift).
    private static let qualityTokens: Set<String> = [
        "fhd", "hd", "uhd", "4k", "sd", "raw", "h265", "hevc", "50fps",
    ]

    public static func normalize(_ raw: String) -> String {
        var text = raw
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: posix)
            .lowercased()
        text = text.replacingOccurrences(of: "&", with: " et ")
        text = stripCountryPrefixes(text)
        text = stripQualityTokens(text)
        text = stripPunctuationKeepingPlus(text)
        return collapseWhitespace(text)
    }

    /// Préfixes pays en tête : `FR:`, `FR |`, `|FR|`, `[FR]`, `FR -`.
    private static func stripCountryPrefixes(_ input: String) -> String {
        var text = input
        let patterns = [
            #"^[a-z]{2}:\s*"#,
            #"^[a-z]{2}\s*\|\s*"#,
            #"^\|[a-z]{2}\|\s*"#,
            #"^\[[a-z]{2}\]\s*"#,
            #"^[a-z]{2}\s*-\s*"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        return text
    }

    private static func stripQualityTokens(_ input: String) -> String {
        let parts = input.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let kept = parts.filter { token in
            let trimmed = token.trimmingCharacters(in: CharacterSet(charactersIn: "()[]{}"))
            return !qualityTokens.contains(trimmed)
        }
        return kept.joined(separator: " ")
    }

    /// Conserve lettres, chiffres, `+` et espaces ; le reste devient espace.
    private static func stripPunctuationKeepingPlus(_ input: String) -> String {
        var out = String()
        out.reserveCapacity(input.count)
        for char in input {
            if char.isLetter || char.isNumber || char == "+" || char.isWhitespace {
                out.append(char)
            } else {
                out.append(" ")
            }
        }
        return out
    }

    private static func collapseWhitespace(_ input: String) -> String {
        let parts = input.split(whereSeparator: { $0.isWhitespace })
        return parts.joined(separator: " ")
    }

    /// Symboles typiques des rangées séparateurs playlist (`▬▬ FRANCE ▬▬`, `════`, etc.).
    private static let separatorGlyphs: Set<Character> = [
        "▬", "═", "─", "—", "–", "-", "_", "*", "#", "=", "·",
    ]

    /// `true` pour un nom vide ou une bannière (surtout des symboles de séparation, texte optionnel).
    /// Ne traite pas comme séparateur un vrai nom avec tiret (`Canal+ - Sport`) ni `24/7`.
    public static func isSeparatorChannelName(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        var contentCount = 0
        var separatorCount = 0
        var hasSeparatorGlyph = false
        var contentHasOtherPunctuation = false
        for char in trimmed {
            if char.isWhitespace {
                separatorCount += 1
            } else if separatorGlyphs.contains(char) {
                separatorCount += 1
                hasSeparatorGlyph = true
            } else if char.isLetter || char.isNumber || char == "+" {
                contentCount += 1
            } else {
                contentCount += 1
                contentHasOtherPunctuation = true
            }
        }
        if contentCount == 0 { return true }
        // `/`, `@`, etc. : chaîne réelle (ex. `24/7`), pas une bannière.
        if contentHasOtherPunctuation { return false }
        guard hasSeparatorGlyph else { return false }
        // Bannière encadrée (`— Cinéma —`, `*** NEWS ***`) ou décoration dominante.
        if let first = trimmed.first, let last = trimmed.last,
           separatorGlyphs.contains(first), separatorGlyphs.contains(last) {
            return true
        }
        return separatorCount >= contentCount
    }
}
