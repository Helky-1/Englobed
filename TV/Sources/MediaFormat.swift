import Foundation

/// Formats d’affichage média — `FormatStyle` plutôt que `String(format:)`.
enum MediaFormat {
    /// Horloge lecture `m:ss` / `h:mm:ss` (secondes).
    static func clock(seconds: Double) -> String {
        let total = Int(seconds.isFinite ? max(seconds, 0) : 0)
        let hours = total / 3600
        let minutes = (total / 60) % 60
        let secs = total % 60
        if hours > 0 {
            return "\(hours):\(pad2(minutes)):\(pad2(secs))"
        }
        return "\(minutes):\(pad2(secs))"
    }

    /// Horloge depuis une durée en millisecondes.
    static func clock(milliseconds: Double) -> String {
        clock(seconds: milliseconds / 1000)
    }

    /// Décalage sync sous-titres, ex. `+1.25 s`.
    static func syncOffset(_ seconds: Double) -> String {
        let value = seconds.formatted(
            .number
                .sign(strategy: .always())
                .precision(.fractionLength(2))
        )
        return "\(value) s"
    }

    /// Débit, ex. `8.5 Mbps`.
    static func mbps(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) Mbps"
    }

    /// Cadence, ex. `23.976 fps`.
    static func fps(_ value: Double) -> String {
        // Jusqu’à 3 décimales utiles ; `FormatStyle` évite `String(format: "%.3g")`.
        let trimmed = value.formatted(.number.precision(.fractionLength(0...3)))
        return "\(trimmed) fps"
    }

    /// Secondes entières, ex. `12 s`.
    static func wholeSeconds(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)))) s"
    }

    /// Code épisode `S02E07` (pas de locale — identifiant fixe).
    static func episodeCode(season: Int?, episode: Int) -> String {
        let e = "E\(pad2(episode))"
        guard let season else { return e }
        return "S\(pad2(season))" + e
    }

    private static func pad2(_ value: Int) -> String {
        value.formatted(.number.precision(.integerLength(2)))
    }
}
