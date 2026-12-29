import SwiftUI

struct CircleGlassButton: View {
    enum Appearance {
        case glass
        case plain
        case prominent
    }

    let label: String
    let systemImage: String
    var appearance: Appearance = .glass
    var size: CGFloat = 84
    var isSelected = false
    var selectionColor: Color = EnglobedTheme.Design.accent
    var isEnabled = true
    var isLoading = false
    var glassTransition: GlassEffectTransition = .identity
    var onFocusChange: ((Bool) -> Void)? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Focused(content: { _ in
                Group {
                    if isLoading {
                        ProgressView()
                            .frame(width: size, height: size)
                    } else {
                        Image(systemName: systemImage)
                            .font(EnglobedTheme.Design.icon(32, .semibold))
                            .frame(width: size, height: size)
                    }
                }
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .circle,
                appearance: styleAppearance,
                isSelected: isSelected,
                selectionColor: selectionColor,
                showsBorder: false
            )
        )
        .glassEffectTransition(glassTransition)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var styleAppearance: RefonteCommandButtonStyle.Appearance {
        switch appearance {
        case .glass: return .glass
        case .plain: return .plain
        case .prominent: return .prominent
        }
    }
}

#if DEBUG
#Preview("Verre") {
    CircleGlassButton(label: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Sans fond") {
    CircleGlassButton(label: RefonteDemoData.previous, systemImage: "backward.fill", appearance: .plain, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Prioritaire") {
    CircleGlassButton(label: RefonteDemoData.play, systemImage: "play.fill", appearance: .prominent, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Chargement") {
    CircleGlassButton(label: RefonteDemoData.information, systemImage: "info.circle", isLoading: true, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    CircleGlassButton(label: RefonteDemoData.information, systemImage: "info.circle", isEnabled: false, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
