import EnglobeDCore
import IPTVKit
import SwiftUI
import UIKit

// MARK: - Chrome de focus violet de la rangée guide (extension de GuideUIKitRowCell)

extension GuideUIKitRowCell {
    /// Chrome de focus violet du guide (exception Direct documentée dans
    /// `docs/design-regles.md`) : dégradé violet, bordure 3 pt, ombre violette.
    func applyFocusChrome(to button: UIButton, focused: Bool) {
        let scale = focused && !GuideUIKitTheme.reduceMotion
            ? LiveTVStyle.focusScale
            : 1
        button.transform = CGAffineTransform(scaleX: scale, y: scale)
        button.layer.borderWidth = focused ? LiveTVStyle.focusBorderWidth : 0
        button.layer.borderColor = focused ? GuideUIKitTheme.focusBorder.cgColor : nil
        button.layer.shadowOpacity = focused ? Float(LiveTVStyle.focusShadowOpacity) : 0
        button.layer.shadowRadius = focused ? LiveTVStyle.focusShadowRadius : 0
        button.layer.shadowOffset = focused
            ? CGSize(width: 0, height: LiveTVStyle.focusShadowY)
            : .zero
        button.layer.shadowColor = GuideUIKitTheme.focusBorder.cgColor

        if button === stationButton {
            applyFocusFill(
                to: button,
                focused: focused,
                restingColor: GuideUIKitTheme.surface(alpha: 0.55)
            )
            nameLabel.textColor = GuideUIKitTheme.primaryText
            nowLabel.textColor = focused
                ? UIColor(LiveTVStyle.textSecondaryFocused)
                : GuideUIKitTheme.tertiaryText
            logoFallback.textColor = GuideUIKitTheme.secondaryText
            return
        }

        let isLive = button.tag == 1
        let restingColor = isLive && !reduceTransparency
            ? GuideUIKitTheme.accent.withAlphaComponent(0.35)
            : GuideUIKitTheme.surface
        applyFocusFill(to: button, focused: focused, restingColor: restingColor)
        var config = button.configuration ?? UIButton.Configuration.plain()
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = GuideUIKitTheme.font(.caption2, .medium)
            outgoing.foregroundColor = GuideUIKitTheme.primaryText
            return outgoing
        }
        button.configuration = config
    }

    func applyFocusFill(to button: UIButton, focused: Bool, restingColor: UIColor) {
        guard focused else {
            removeFocusGradient(from: button)
            button.backgroundColor = restingColor
            return
        }
        if reduceTransparency {
            removeFocusGradient(from: button)
            button.backgroundColor = GuideUIKitTheme.focusSolid
        } else {
            button.backgroundColor = .clear
            addFocusGradient(to: button)
        }
    }

    func focusGradientLayer(for button: UIButton) -> CAGradientLayer? {
        button.layer.sublayers?.first { $0.name == "liveTVFocusGradient" } as? CAGradientLayer
    }

    /// Dégradé violet 40 % → 15 % à 100° (même géométrie que `LiveTVStyle`).
    func addFocusGradient(to button: UIButton) {
        removeFocusGradient(from: button)
        let gradient = CAGradientLayer()
        gradient.name = "liveTVFocusGradient"
        gradient.colors = GuideUIKitTheme.focusGradientColors.map { $0.cgColor }
        let radians = 100 * Double.pi / 180
        let dx = sin(radians)
        let dy = -cos(radians)
        gradient.startPoint = CGPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2)
        gradient.endPoint = CGPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2)
        gradient.cornerRadius = button.layer.cornerRadius
        gradient.frame = button.bounds
        button.layer.insertSublayer(gradient, at: 0)
    }

    func removeFocusGradient(from button: UIButton) {
        focusGradientLayer(for: button)?.removeFromSuperlayer()
    }
}
