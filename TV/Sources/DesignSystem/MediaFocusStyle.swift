import SwiftUI

struct MediaFocusStyle: ViewModifier {
    enum Kind {
        case card
        case row
        case button
        case ring

        var focusedScale: CGFloat {
            switch self {
            case .card: return EnglobedTheme.metrics.mediaCardFocusScale
            case .row, .button: return EnglobedTheme.metrics.mediaRowButtonFocusScale
            case .ring: return 1
            }
        }
    }

    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: Kind
    let cornerRadius: CGFloat
    var showsRing = true

    func body(content: Content) -> some View {
        let showsElevation = focused && !reduceMotion
        let scale = showsElevation ? kind.focusedScale : 1

        content
            .scaleEffect(scale)
            .shadow(
                color: .black.opacity(showsElevation ? EnglobedTheme.metrics.mediaFocusShadowOpacity : 0),
                radius: showsElevation ? MediaTheme.focusShadowRadius : 0,
                y: showsElevation ? MediaTheme.focusShadowOffset : 0
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius + MediaTheme.focusRingOffset, style: .continuous)
                    .stroke(EnglobedDesign.focus, lineWidth: MediaTheme.focusRingWidth)
                    .padding(-(MediaTheme.focusRingOffset + MediaTheme.focusRingWidth / 2))
                    .opacity(focused && showsRing ? 1 : 0)
            }
            .animation(
                .easeOut(duration: reduceMotion
                    ? EnglobedTheme.metrics.mediaFocusReduceMotionDuration
                    : EnglobedTheme.metrics.mediaFocusAnimationDuration),
                value: focused
            )
    }
}

extension View {
    func mediaFocus(
        _ kind: MediaFocusStyle.Kind,
        cornerRadius: CGFloat,
        showsRing: Bool = true
    ) -> some View {
        modifier(MediaFocusStyle(kind: kind, cornerRadius: cornerRadius, showsRing: showsRing))
    }

    func mediaFocusReserve() -> some View {
        padding(MediaTheme.focusReserve)
    }
}
