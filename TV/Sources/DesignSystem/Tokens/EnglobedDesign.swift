import SwiftUI

enum EnglobedDesign {
    static let defaultBackground = Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
    static let defaultAccent = Color(red: 159 / 255, green: 146 / 255, blue: 1)

    static var background: Color { EnglobedTheme.background }
    static var accent: Color { EnglobedTheme.brand500 }
}

extension EnglobedTheme {
    typealias Design = EnglobedDesign
}
