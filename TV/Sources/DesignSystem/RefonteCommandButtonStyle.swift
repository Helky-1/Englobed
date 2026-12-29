import SwiftUI

struct RefonteCommandButtonStyle: ButtonStyle {
    enum Shape {
        case capsule
        case circle
        case rounded(CGFloat)
    }

    enum Appearance: Equatable {
        case glass
        case prominent
        case destructive
        case plain
        case surface
        case card
    }

    let shape: Shape
    let appearance: Appearance
    var isSelected = false
    var selectionColor: Color = EnglobedTheme.Design.accent
    var showsBorder = true

    func makeBody(configuration: Configuration) -> some View {
        RefonteCommandButtonBody(configuration: configuration, style: self)
    }
}
