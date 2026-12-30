import Foundation

/// Initiales de repli de la tuile logo, calculées depuis le **nom brut** de la
/// playlist. Fonction pure (aucun état) — testable sans tvOS.
///
/// Les initiales ne doivent pas venir du préfixe pays. Étapes :
/// 1. Si le nom contient `:`, prendre le texte **après le premier `:`**.
/// 2. Sinon, retirer un préfixe de 2 ou 3 lettres suivi de `|` (`FR|`, `|FR|`).
/// 3. Retirer les jetons de qualité (`HD`, `FHD`, `4K`, `SD`…) — pour les initiales
///    seulement ; le nom affiché reste le nom brut (`IPTVChannelDisplayName`).
/// 4. S'il ne reste rien, repartir du nom brut.
/// 5. Appliquer la règle d'initiales : première lettre de chaque mot (3 mots max) ;
///    mot unique → ses 3 premières lettres.
public enum IPTVChannelInitials {
    /// Préfixe pays en tête de nom : 2 ou 3 lettres suivies de `|` (`FR|`, `|FR|`).
    private static let pipePrefixRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: #"^\s*\|?[A-Za-z]{2,3}\|\s*"#)
    }()

    public static func forName(_ raw: String) -> String {
        var name = raw
        if let colon = name.firstIndex(of: ":") {
            // 1. Texte après le premier `:`.
            name = String(name[name.index(after: colon)...])
        } else {
            // 2. Préfixe de 2 ou 3 lettres suivi de `|`.
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            name = pipePrefixRegex.stringByReplacingMatches(in: name, range: range, withTemplate: "")
        }
        // 3. Jetons de qualité (pour les initiales seulement).
        name = IPTVChannelDisplayName.removingQualityTokens(name)
        // 4. S'il ne reste rien, repartir du nom brut.
        if words(of: name).isEmpty {
            name = raw
        }
        // 5. Règle d'initiales.
        return initials(from: name)
    }

    private static func words(of name: String) -> [Substring] {
        name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
    }

    private static func initials(from name: String) -> String {
        let words = words(of: name)
        if words.count >= 2 {
            return words.prefix(3).map { $0.prefix(1).uppercased() }.joined()
        }
        guard let word = words.first else { return "" }
        return word.prefix(3).uppercased()
    }
}
