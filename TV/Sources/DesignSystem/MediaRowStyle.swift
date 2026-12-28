import SwiftUI

struct MediaRowStyle: ButtonStyle {
    var cornerRadius: CGFloat = EnglobedTheme.Design.rowCornerRadius

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? EnglobedTheme.Design.opaqueSurface : EnglobedTheme.Design.opaqueSurface,
                    in: .rect(cornerRadius: cornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(EnglobedTheme.Design.border, lineWidth: 1)
                }
                .mediaFocus(.row, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}
