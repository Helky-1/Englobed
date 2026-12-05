import Testing
@testable import EnglobeDCore

/// Couples texte / fond déclarés dans `Theme` (TV) — valeurs sRGB 0…1.
private enum ThemeContrastPairs {
    // Fond page ≈ #070707
    static let background = (7.0 / 255, 7.0 / 255, 7.0 / 255)
    // gray200 / gray300 / gray400 sur fond
    static let gray200 = (209.0 / 255, 209.0 / 255, 209.0 / 255)
    static let gray300 = (202.0 / 255, 202.0 / 255, 202.0 / 255)
    static let gray400 = (143.0 / 255, 143.0 / 255, 143.0 / 255)
    static let white = (1.0, 1.0, 1.0)
}

@Test func themeTextOnBackgroundMeetsAA() {
    let bg = ThemeContrastPairs.background
    for fg in [
        ThemeContrastPairs.white,
        ThemeContrastPairs.gray200,
        ThemeContrastPairs.gray300,
        ThemeContrastPairs.gray400,
    ] {
        let ratio = ContrastRatio.ratio(
            foreground: fg.0, fg.1, fg.2,
            background: bg.0, bg.1, bg.2
        )
        #expect(ratio >= ContrastRatio.aaNormal)
    }
}

@Test func gray500OnBackgroundFailsAA() {
    // Documente pourquoi gray500 ne doit plus servir de texte.
    let gray500 = (90.0 / 255, 90.0 / 255, 90.0 / 255)
    let bg = ThemeContrastPairs.background
    let ratio = ContrastRatio.ratio(
        foreground: gray500.0, gray500.1, gray500.2,
        background: bg.0, bg.1, bg.2
    )
    #expect(ratio < ContrastRatio.aaNormal)
}
