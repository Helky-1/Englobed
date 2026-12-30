import Foundation
import Testing
@testable import IPTVKit

/// Initiales de repli calculées depuis le nom brut — jamais depuis le préfixe pays.
@Test func initialsMatchSpecExamples() {
    let cases: [(String, String)] = [
        ("FR: TF1 HD", "TF1"),
        ("FR: CANAL+ SPORT", "CS"),
        ("BE| LA UNE", "LU"),
        ("|FR| ARTE FHD", "ART"),
        ("M6", "M6"),
    ]
    for (raw, expected) in cases {
        #expect(IPTVChannelInitials.forName(raw) == expected, "raw: \(raw)")
    }
}

@Test func initialsNeverComeFromColonPrefix() {
    // Le préfixe avant « : » ne fournit aucune initiale.
    #expect(IPTVChannelInitials.forName("FR: TF1") == "TF1")
    #expect(IPTVChannelInitials.forName("BE: LA UNE") == "LU")
    // Seul le texte après le **premier** « : » compte.
    #expect(IPTVChannelInitials.forName("FR: BE: TF1") == "BT")
}

@Test func initialsStripPipePrefixOnlyWithoutColon() {
    #expect(IPTVChannelInitials.forName("FR|TF1") == "TF1")
    #expect(IPTVChannelInitials.forName("|FR|ARTE") == "ART")
    #expect(IPTVChannelInitials.forName("USA| CNN") == "CNN")
    // Un préfixe de 4 lettres ou plus n'est pas retiré (règle : 2 ou 3 lettres).
    #expect(IPTVChannelInitials.forName("FRAN| TF1") == "FT")
}

@Test func initialsRemoveQualityTokensForInitialsOnly() {
    #expect(IPTVChannelInitials.forName("TF1 HD") == "TF1")
    #expect(IPTVChannelInitials.forName("ARTE FHD") == "ART")
    #expect(IPTVChannelInitials.forName("CANAL+ SPORT 4K") == "CS")
    // Un jeton collé à un mot n'est pas retiré.
    #expect(IPTVChannelInitials.forName("M6HD") == "M6H")
}

@Test func initialsFallBackToRawNameWhenNothingRemains() {
    // Après retrait du préfixe et des jetons, s'il ne reste rien → nom brut.
    #expect(IPTVChannelInitials.forName("FR: HD") == "FH")
    #expect(IPTVChannelInitials.forName("HD") == "HD")
}

@Test func initialsSingleWordTakesThreeLetters() {
    #expect(IPTVChannelInitials.forName("M6") == "M6")
    #expect(IPTVChannelInitials.forName("TF1") == "TF1")
    #expect(IPTVChannelInitials.forName("CANAL") == "CAN")
    #expect(IPTVChannelInitials.forName("A") == "A")
}

@Test func initialsMultipleWordsTakeFirstLettersUpToThree() {
    #expect(IPTVChannelInitials.forName("LA UNE") == "LU")
    #expect(IPTVChannelInitials.forName("CANAL+ SPORT") == "CS")
    #expect(IPTVChannelInitials.forName("TF1 SÉRIE FILMS") == "TSF")
    // Au-delà de 3 mots, seuls les 3 premiers contribuent.
    #expect(IPTVChannelInitials.forName("UN DEUX TROIS QUATRE") == "UDT")
}

@Test func initialsEmptyNameYieldsEmpty() {
    #expect(IPTVChannelInitials.forName("") == "")
}
