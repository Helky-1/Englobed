import Testing
@testable import EnglobeDCore

/// Couples texte / fond alignés sur `Theme` (TV) — sRGB 0…1.
/// Toute modification des gris Theme doit mettre à jour ces constantes.
private enum ThemeContrastPairs {
    /// Fond page `#0B0D10`.
    static let background = (11.0 / 255, 13.0 / 255, 16.0 / 255)
    /// Surfaces cartes / rangées.
    static let gray800 = (28.0 / 255, 28.0 / 255, 28.0 / 255)
    static let gray900 = (16.0 / 255, 16.0 / 255, 16.0 / 255)

    static let gray200 = (209.0 / 255, 209.0 / 255, 209.0 / 255)
    static let gray300 = (202.0 / 255, 202.0 / 255, 202.0 / 255)
    /// Texte secondaire / méta (corps).
    static let gray400 = (143.0 / 255, 143.0 / 255, 143.0 / 255)
    /// Séparateurs / puces — pas de texte courant (seuil large 3:1).
    static let gray500 = (110.0 / 255, 110.0 / 255, 110.0 / 255)
    static let white = (1.0, 1.0, 1.0)

    static let bodyForegrounds = [white, gray200, gray300, gray400]
    static let surfaces = [background, gray800, gray900]
}

private func contrast(
    _ fg: (Double, Double, Double),
    _ bg: (Double, Double, Double)
) -> Double {
    ContrastRatio.ratio(
        foreground: fg.0, fg.1, fg.2,
        background: bg.0, bg.1, bg.2
    )
}

@Test func themeBodyTextMeetsAAOnAllSurfaces() {
    for fg in ThemeContrastPairs.bodyForegrounds {
        for bg in ThemeContrastPairs.surfaces {
            #expect(contrast(fg, bg) >= ContrastRatio.aaNormal)
        }
    }
}

@Test func themeGray500MeetsLargeOnAllSurfaces() {
    let fg = ThemeContrastPairs.gray500
    for bg in ThemeContrastPairs.surfaces {
        #expect(contrast(fg, bg) >= ContrastRatio.aaLarge)
    }
}

@Test func themeGray500FailsBodyAAOnCardSurface() {
    // Documente : gray500 reste sous 4,5:1 sur gray800 → interdit pour le texte courant.
    let ratio = contrast(ThemeContrastPairs.gray500, ThemeContrastPairs.gray800)
    #expect(ratio < ContrastRatio.aaNormal)
    #expect(ratio >= ContrastRatio.aaLarge)
}
