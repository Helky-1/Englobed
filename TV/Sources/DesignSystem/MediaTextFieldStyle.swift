import SwiftUI

struct MediaTextFieldStyle: ViewModifier {
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(MediaTheme.font(.body))
            .foregroundStyle(MediaTheme.textPrimary)
            .tint(MediaTheme.accent)
            .padding(.horizontal, MediaTheme.controlHorizontalPadding)
            .frame(minHeight: MediaTheme.primaryControlHeight)
            .background(
                MediaTheme.surfaceElevated,
                in: .rect(cornerRadius: MediaTheme.controlCornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: MediaTheme.controlCornerRadius, style: .continuous)
                    .stroke(
                        isFocused ? MediaTheme.focusRing : MediaTheme.border,
                        lineWidth: isFocused ? MediaTheme.focusRingWidth : 1
                    )
            }
    }
}

extension View {
    func mediaTextField(isFocused: Bool) -> some View {
        modifier(MediaTextFieldStyle(isFocused: isFocused))
    }
}
