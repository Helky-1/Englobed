import Testing
@testable import EnglobeDCore

@Test func logoTintStableForSameName() {
    let a = ChannelLogoTint.hue(forName: "Info Plus")
    let b = ChannelLogoTint.hue(forName: "Info Plus")
    #expect(a == b)
    #expect(a >= 0 && a < 1)
}

@Test func logoTintDiffersAcrossNames() {
    let a = ChannelLogoTint.hue(forName: "TF1")
    let b = ChannelLogoTint.hue(forName: "France 2")
    #expect(a != b)
}

@Test func logoTintEmptyNameIsStableDefault() {
    let a = ChannelLogoTint.hue(forName: "")
    let b = ChannelLogoTint.hue(forName: "   ")
    #expect(a == b)
    #expect(a == 0.58)
}
