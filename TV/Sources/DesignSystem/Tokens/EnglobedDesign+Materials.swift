import SwiftUI

extension EnglobedDesign {
    static let opaqueSurface = Color(red: 28 / 255, green: 31 / 255, blue: 37 / 255)
    static let skeletonSurface = opaqueSurface
    static let border = Color.white.opacity(0.21)
    static let selectionOpacity = 0.28
    static let selection = Color.white.opacity(selectionOpacity)
    static let progressTrack = Color.white.opacity(0.35)
    static let badgeBackground = Color.black.opacity(0.75)
    static let opaqueBadgeBackground = Color.black
    static let liveBadgeBackground = liveFill.opacity(0.9)
    static var accentBadgeBackground: Color { accent.opacity(0.92) }
}
