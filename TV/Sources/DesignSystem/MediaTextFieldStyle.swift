import SwiftUI

struct MediaTextFieldStyle: ViewModifier {
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(EnglobedTheme.Design.font(.body))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .tint(EnglobedTheme.Design.accent)
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .frame(minHeight: EnglobedTheme.Design.primaryControlHeight)
            .background(
                EnglobedTheme.Design.opaqueSurface,
                in: .rect(cornerRadius: EnglobedTheme.Design.controlCornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedTheme.Design.controlCornerRadius, style: .continuous)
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
