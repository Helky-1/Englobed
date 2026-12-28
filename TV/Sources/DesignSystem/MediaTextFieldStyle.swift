import SwiftUI

struct MediaTextFieldStyle: ViewModifier {
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(EnglobedTheme.Design.font(.body))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .tint(EnglobedTheme.Design.accent)
            .padding(.horizontal, MediaTheme.controlHorizontalPadding)
            .frame(minHeight: MediaTheme.primaryControlHeight)
            .background(
                EnglobedTheme.Design.opaqueSurface,
                in: .rect(cornerRadius: MediaTheme.controlCornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: MediaTheme.controlCornerRadius, style: .continuous)
                    .stroke(
                        isFocused ? MediaTheme.focusRing : EnglobedTheme.Design.border,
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
