import Foundation
import Testing
@testable import IPTVKit

/// Vérifie la table de correspondance jeton → badge et le retrait du nom affiché.
/// Règle absolue : aucun jeton collé à un mot n'est détecté, aucun autre jeton n'est retiré.
@Test func displayNameRecognizesEachQualityToken() {
    let cases: [(String, String, IPTVChannelDisplayQuality)] = [
        ("TF1 4K", "TF1", .fourK),
        ("TF1 UHD", "TF1", .fourK),
        ("TF1 2160p", "TF1", .fourK),
        ("TF1 FHD", "TF1", .fhd),
        ("TF1 Full HD", "TF1", .fhd),
        ("TF1 1080p", "TF1", .fhd),
        ("TF1 HD", "TF1", .hd),
        ("TF1 720p", "TF1", .hd),
        ("TF1 SD", "TF1", .sd),
        ("TF1 576p", "TF1", .sd),
        ("TF1 480p", "TF1", .sd),
    ]
    for (raw, expectedName, expectedQuality) in cases {
        let result = IPTVChannelDisplayName.make(raw: raw)
        #expect(result.name == expectedName, "raw: \(raw)")
        #expect(result.quality == expectedQuality, "raw: \(raw)")
    }
}

@Test func displayNameKeepsHighestQualityWhenSeveralTokens() {
    let high = IPTVChannelDisplayName.make(raw: "TF1 HD FHD 4K")
    #expect(high.name == "TF1")
    #expect(high.quality == .fourK)

    let mid = IPTVChannelDisplayName.make(raw: "TF1 HD FHD")
    #expect(mid.name == "TF1")
    #expect(mid.quality == .fhd)

    let low = IPTVChannelDisplayName.make(raw: "TF1 SD HD")
    #expect(low.name == "TF1")
    #expect(low.quality == .hd)
}

@Test func displayNameIsCaseInsensitive() {
    let result = IPTVChannelDisplayName.make(raw: "tf1 fHd")
    #expect(result.name == "tf1")
    #expect(result.quality == .fhd)
    let full = IPTVChannelDisplayName.make(raw: "TF1 full hd")
    #expect(full.name == "TF1")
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

@Test func displayNameRemovesEmptiedBracketsOnly() {
    let bracketed = IPTVChannelDisplayName.make(raw: "TF1 [HD]")
    #expect(bracketed.name == "TF1")
    #expect(bracketed.quality == .hd)

    let parenthesized = IPTVChannelDisplayName.make(raw: "TF1 (FHD)")
    #expect(parenthesized.name == "TF1")
    #expect(parenthesized.quality == .fhd)

    let nested = IPTVChannelDisplayName.make(raw: "TF1 ([HD])")
    #expect(nested.name == "TF1")
    #expect(nested.quality == .hd)

    let kept = IPTVChannelDisplayName.make(raw: "TF1 [HD] HEVC")
    #expect(kept.name == "TF1 HEVC")
    #expect(kept.quality == .hd)

    let nonEmpty = IPTVChannelDisplayName.make(raw: "TF1 [HEVC HD]")
    #expect(nonEmpty.name == "TF1 [HEVC]")
    #expect(nonEmpty.quality == .hd)
}

@Test func displayNameKeepsEverythingElse() {
    let country = IPTVChannelDisplayName.make(raw: "FR| TF1 HD +1")
    #expect(country.name == "FR| TF1 +1")
    #expect(country.quality == .hd)

    let tech = IPTVChannelDisplayName.make(raw: "TF1 HD HEVC 50FPS")
    #expect(tech.name == "TF1 HEVC 50FPS")
    #expect(tech.quality == .hd)

    let accents = IPTVChannelDisplayName.make(raw: "TF1 SÉRIE HD")
    #expect(accents.name == "TF1 SÉRIE")
    #expect(accents.quality == .hd)

    let punctuation = IPTVChannelDisplayName.make(raw: "Canal+ Sport 360 FHD")
    #expect(punctuation.name == "Canal+ Sport 360")
    #expect(punctuation.quality == .fhd)
}

@Test func displayNameFallsBackToRawWhenNothingRemains() {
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
    #expect(result.name == "FR| CANAL+ SPORT 360 MULTIPLEX ÉVÉNEMENT EXCLUSIF DU SOIR")
    #expect(result.quality == .fhd)
}

@Test func displayNameHandlesFiftyCharacterWordWithoutSpaces() {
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

@Test func displayNameCollapsesLeftoverWhitespace() {
    let result = IPTVChannelDisplayName.make(raw: "TF1   HD   HEVC")
    #expect(result.name == "TF1 HEVC")
    #expect(result.quality == .hd)
}
