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
    }

    let shape: Shape
    let appearance: Appearance
    var isSelected = false
    var selectionColor: Color = EnglobedDesign.accent
    var showsBorder = true

    func makeBody(configuration: Configuration) -> some View {
        RefonteCommandButtonBody(configuration: configuration, style: self)
    }
}
