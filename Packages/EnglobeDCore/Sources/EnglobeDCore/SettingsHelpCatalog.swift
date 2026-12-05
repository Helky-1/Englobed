import Foundation

/// Texte d’aide d’un réglage. Les chaînes sont les clés passées à `L()` (français en clair).
public struct SettingsHelpCopy: Equatable, Sendable {
    public var key: String
    public var title: String
    public var explanation: String
    public var example: String?

    public init(key: String, title: String, explanation: String, example: String? = nil) {
        self.key = key
        self.title = title
        self.explanation = explanation
        self.example = example
    }
}

public enum SettingsHelpCatalog: Sendable {
    public static let entries: [SettingsHelpCopy] = [
        SettingsHelpCopy(
            key: "iptv.streamFormat",
            title: "Format du flux",
            explanation: "Auto essaie le MPEG-TS, puis le HLS si le TS ne démarre pas. Le MPEG-TS est en général plus rapide au démarrage. Le HLS passe sur davantage de fournisseurs.",
            example: "Exemple : Auto sur un portail Xtream. Passez en HLS si la chaîne reste noire."
        ),
        SettingsHelpCopy(
            key: "iptv.userAgent",
            title: "User-Agent",
            explanation: "Envoyé seulement avec les chaînes IPTV. Laissé vide, le lecteur garde l’agent par défaut du moteur. Twitch et Stremio ne sont pas concernés.",
            example: "Exemple : laissez le champ vide, sauf si le fournisseur impose un agent."
        ),
        SettingsHelpCopy(
            key: "interface.lightMode",
            title: "Mode Allégé",
            explanation: "Coupe le flou d’arrière-plan, la rotation du héros, les aperçus de cartes et les fondus échelonnés. Aucun rechargement réseau n’est lancé, et les images déjà en cache restent.",
            example: "Exemple : à activer si l’interface accroche ou si l’Apple TV chauffe."
        ),
        SettingsHelpCopy(
            key: "iptv.liveStability",
            title: "Stabilité du direct",
            explanation: "Stable laisse plus de marge de lecture : moins de coupures, mais le direct arrive un peu plus tard. Équilibré garde les valeurs du lecteur. Rapide reste au plus près du direct. Le changement s’applique au prochain zap ou à la prochaine ouverture, pour les chaînes IPTV seulement.",
            example: "Exemple : Stable si une chaîne coupe souvent. Rapide pour zapper au plus près."
        ),
        SettingsHelpCopy(
            key: "app.cache",
            title: "Cache",
            explanation: "Le cache garde les images, catalogues, métadonnées et le guide déjà téléchargés. Le vider prépare un prochain chargement, sans toucher au compte ni à la bibliothèque. Le mode Allégé ne vide pas ce cache.",
            example: "Exemple : vider le cache après des affiches manquantes."
        ),
    ]

    public static func entry(for key: String) -> SettingsHelpCopy? {
        entries.first { $0.key == key }
    }
}
