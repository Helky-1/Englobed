import SwiftUI

struct MediaRowStyle: ButtonStyle {
    var cornerRadius: CGFloat = MediaTheme.rowCornerRadius

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? MediaTheme.surfaceElevated : MediaTheme.surface,
                    in: .rect(cornerRadius: cornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(MediaTheme.border, lineWidth: 1)
                }
                .mediaFocus(.row, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}
