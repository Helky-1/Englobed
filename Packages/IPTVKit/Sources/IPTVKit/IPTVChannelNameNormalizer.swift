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
}
