import Testing
@testable import EnglobeDCore

@Test func menuDismissesOverlayFirst() {
    #expect(ShellMenuBehavior.action(.dismissibleOverlay) == .dismissOverlay)
}

@Test func menuHidesPlayerOverlayThenCloses() {
    #expect(ShellMenuBehavior.action(.playerOverlayVisible) == .hidePlayerOverlay)
    #expect(ShellMenuBehavior.action(.playerRoot) == .closePlayer)
}

@Test func menuPopsNestedThenGoesHomeThenExit() {
    #expect(ShellMenuBehavior.action(.nestedNavigation) == .popNavigation)
    #expect(ShellMenuBehavior.action(.rootTab(isHome: false)) == .goHome)
    #expect(
        ShellMenuBehavior.action(.rootTab(isHome: true), preventAccidentalExit: true, exitArmed: false)
            == .armExit
    )
    #expect(
        ShellMenuBehavior.action(.rootTab(isHome: true), preventAccidentalExit: true, exitArmed: true)
            == .allowExit
    )
    #expect(
        ShellMenuBehavior.action(.rootTab(isHome: true), preventAccidentalExit: false, exitArmed: false)
            == .allowExit
    )
}
