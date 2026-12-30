import Foundation
import Testing
@testable import IPTVKit

/// Vérifie la table de correspondance jeton → badge. Le nom affiché est le nom brut,
/// intact : seule la qualité est détectée, rien n'est retiré ni inséré dans le nom.
@Test func displayNameRecognizesEachQualityToken() {
    let cases: [(String, IPTVChannelDisplayQuality)] = [
        ("TF1 4K", .fourK),
        ("TF1 UHD", .fourK),
        ("TF1 2160p", .fourK),
        ("TF1 FHD", .fhd),
        ("TF1 Full HD", .fhd),
        ("TF1 1080p", .fhd),
        ("TF1 HD", .hd),
        ("TF1 720p", .hd),
        ("TF1 SD", .sd),
        ("TF1 576p", .sd),
        ("TF1 480p", .sd),
    ]
    for (raw, expectedQuality) in cases {
        let result = IPTVChannelDisplayName.make(raw: raw)
        #expect(result.name == raw, "raw: \(raw)")
        #expect(result.quality == expectedQuality, "raw: \(raw)")
    }
}

@Test func displayNameKeepsHighestQualityWhenSeveralTokens() {
    let high = IPTVChannelDisplayName.make(raw: "TF1 HD FHD 4K")
    #expect(high.name == "TF1 HD FHD 4K")
    #expect(high.quality == .fourK)

    let mid = IPTVChannelDisplayName.make(raw: "TF1 HD FHD")
    #expect(mid.name == "TF1 HD FHD")
    #expect(mid.quality == .fhd)

    let low = IPTVChannelDisplayName.make(raw: "TF1 SD HD")
    #expect(low.name == "TF1 SD HD")
    #expect(low.quality == .hd)
}

@Test func displayNameIsCaseInsensitive() {
    let result = IPTVChannelDisplayName.make(raw: "tf1 fHd")
    #expect(result.name == "tf1 fHd")
    #expect(result.quality == .fhd)
    let full = IPTVChannelDisplayName.make(raw: "TF1 full hd")
    #expect(full.name == "TF1 full hd")
    #expect(full.quality == .fhd)
}

@Test func displayNameNeverMatchesTokenGluedToAWord() {
    for raw in ["M6HD", "HD1", "TF1HD", "UHD1", "Canal+SportFHD", "SD50"] {
        let result = IPTVChannelDisplayName.make(raw: raw)
        #expect(result.name == raw, "raw: \(raw)")
        #expect(result.quality == nil, "raw: \(raw)")
    }
}

@Test func displayNameWithoutTokenHasNoBadge() {
    let result = IPTVChannelDisplayName.make(raw: "TF1")
    #expect(result.name == "TF1")
    #expect(result.quality == nil)
    let hevcOnly = IPTVChannelDisplayName.make(raw: "TF1 HEVC 50FPS")
    #expect(hevcOnly.name == "TF1 HEVC 50FPS")
    #expect(hevcOnly.quality == nil)
}

@Test func displayNameKeepsBracketsAndPrefixesInRawName() {
    // Le nom brut est conservé : crochets, parenthèses et préfixes pays inclus.
    let bracketed = IPTVChannelDisplayName.make(raw: "TF1 [HD]")
    #expect(bracketed.name == "TF1 [HD]")
    #expect(bracketed.quality == .hd)

    let parenthesized = IPTVChannelDisplayName.make(raw: "TF1 (FHD)")
    #expect(parenthesized.name == "TF1 (FHD)")
    #expect(parenthesized.quality == .fhd)

    let country = IPTVChannelDisplayName.make(raw: "FR: TF1 HD")
    #expect(country.name == "FR: TF1 HD")
    #expect(country.quality == .hd)

    let pipe = IPTVChannelDisplayName.make(raw: "FR| TF1 HD +1")
    #expect(pipe.name == "FR| TF1 HD +1")
    #expect(pipe.quality == .hd)
}

@Test func displayNameKeepsEverythingElse() {
    let tech = IPTVChannelDisplayName.make(raw: "TF1 HD HEVC 50FPS")
    #expect(tech.name == "TF1 HD HEVC 50FPS")
    #expect(tech.quality == .hd)

    let accents = IPTVChannelDisplayName.make(raw: "TF1 SÉRIE HD")
    #expect(accents.name == "TF1 SÉRIE HD")
    #expect(accents.quality == .hd)

    let punctuation = IPTVChannelDisplayName.make(raw: "Canal+ Sport 360 FHD")
    #expect(punctuation.name == "Canal+ Sport 360 FHD")
    #expect(punctuation.quality == .fhd)
}

@Test func displayNameDetectsQualityWhenNameIsOnlyAToken() {
    let result = IPTVChannelDisplayName.make(raw: "HD")
    #expect(result.name == "HD")
    #expect(result.quality == .hd)
    let bracketed = IPTVChannelDisplayName.make(raw: "[FHD]")
    #expect(bracketed.name == "[FHD]")
    #expect(bracketed.quality == .fhd)
}

@Test func displayNameHandlesLongMultiplexName() {
    let raw = "FR| CANAL+ SPORT 360 MULTIPLEX ÉVÉNEMENT EXCLUSIF DU SOIR FHD"
    let result = IPTVChannelDisplayName.make(raw: raw)
    #expect(result.name == raw)
    #expect(result.quality == .fhd)
}

@Test func displayNameHandlesFiftyCharacterWordWithoutSpaces() {
    // Nom intégral, aucun point de coupure inséré, toujours sans badge. Le retour à
    // la ligne d'un mot si long est assuré par le conteneur (.byWordWrapping), pas
    // par une modification du nom.
    let raw = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwx"
    #expect(raw.count == 50)
    let result = IPTVChannelDisplayName.make(raw: raw)
    #expect(result.name == raw)
    #expect(result.quality == nil)

    let glued = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnHDqrstuvwx"
    let gluedResult = IPTVChannelDisplayName.make(raw: glued)
    #expect(gluedResult.name == glued)
    #expect(gluedResult.quality == nil)
}

@Test func displayNamePreservesRawWhitespace() {
    // Le nom brut est conservé tel quel, espaces inclus.
    let result = IPTVChannelDisplayName.make(raw: "TF1   HD   HEVC")
    #expect(result.name == "TF1   HD   HEVC")
    #expect(result.quality == .hd)
}
