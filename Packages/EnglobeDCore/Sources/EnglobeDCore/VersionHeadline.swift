import Foundation

/// Titre de carte version, construit une fois hors de la vue.
/// N’invente aucune donnée : seuls les badges non vides sont joints.
public enum VersionHeadline: Sendable {
    /// « 4K · Dolby Vision », « 1080p · WEB-DL », ou `fallback` si rien n’est connu.
    /// La qualité rejoint le titre seulement en l’absence de HDR (elle reste une pastille sinon).
    public static func make(
        resolutionBadge: String?,
        hdrBadge: String?,
        qualityBadge: String?,
        fallback: String
    ) -> String {
        var parts: [String] = []
        if let resolution = nonempty(resolutionBadge) { parts.append(resolution) }
        let hdr = nonempty(hdrBadge)
        if let hdr { parts.append(hdr) }
        if hdr == nil, let quality = nonempty(qualityBadge) { parts.append(quality) }
        if parts.isEmpty { return fallback }
        return parts.joined(separator: " · ")
    }

    /// Vrai quand la qualité n’a pas été consommée par le titre (pastille restante).
    public static func qualityRemainsChip(hdrBadge: String?) -> Bool {
        nonempty(hdrBadge) != nil
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
