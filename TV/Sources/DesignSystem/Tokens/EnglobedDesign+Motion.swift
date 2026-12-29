import SwiftUI

extension EnglobedDesign {
    static let fadeFast: Double = 0.2
    static let fadeBase: Double = 0.25
    static let fadeSlow: Double = 0.3

    static func animation(reduceMotion: Bool, duration: Double = fadeFast) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: duration)
    }
}
