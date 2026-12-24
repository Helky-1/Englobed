import SwiftUI

struct MediaMenuRowStyle: ButtonStyle {
    var isSelected = false
    var cornerRadius: CGFloat = MediaTheme.rowCornerRadius

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(MediaTheme.font(.body, .medium))
                .foregroundStyle(MediaTheme.textPrimary)
                .padding(.horizontal, MediaTheme.contentSpacing)
                .frame(maxWidth: .infinity, minHeight: MediaTheme.controlHeight, alignment: .leading)
                .background(
                    focused
                        ? MediaTheme.surfaceElevated
                        : (isSelected ? MediaTheme.accent.opacity(0.14) : MediaTheme.surface),
                    in: .rect(cornerRadius: cornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(isSelected ? MediaTheme.accent : MediaTheme.border, lineWidth: 1)
                }
                .mediaFocus(.row, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
