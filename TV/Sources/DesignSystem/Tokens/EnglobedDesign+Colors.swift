import EnglobeDCore
import SwiftUI
import UIKit

extension EnglobedDesign {
    static let ink = Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
    static let primaryText = Color(red: 244 / 255, green: 246 / 255, blue: 248 / 255)
    static let secondaryText = Color(red: 227 / 255, green: 230 / 255, blue: 234 / 255)
    static let tertiaryText = Color(red: 174 / 255, green: 180 / 255, blue: 189 / 255)
    static let overlaySecondaryText = Color(red: 207 / 255, green: 213 / 255, blue: 220 / 255)
    static let focus = Color.white
    static let live = Color(red: 1, green: 0.45, blue: 0.45)
    static let liveFill = Color(red: 201 / 255, green: 54 / 255, blue: 50 / 255)
    static let error = Color(red: 1, green: 0.45, blue: 0.45)

    static var onAccent: Color {
        let color = UIColor(accent)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return ink }

        let inkRatio = ContrastRatio.ratio(
            foreground: Double(red), Double(green), Double(blue),
            background: 11 / 255, 13 / 255, 16 / 255
        )
        let primaryRatio = ContrastRatio.ratio(
            foreground: Double(red), Double(green), Double(blue),
            background: 244 / 255, 246 / 255, 248 / 255
        )
        return inkRatio >= primaryRatio ? ink : primaryText
    }
}
