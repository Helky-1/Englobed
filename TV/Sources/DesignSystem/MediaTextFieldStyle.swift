import SwiftUI

struct MediaTextFieldStyle: ViewModifier {
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .font(EnglobedDesign.font(.body))
            .foregroundStyle(EnglobedDesign.primaryText)
            .tint(EnglobedDesign.accent)
            .padding(.horizontal, EnglobedDesign.space24)
            .frame(minHeight: EnglobedDesign.primaryControlHeight)
            .background(
                EnglobedDesign.opaqueSurface,
                in: .rect(cornerRadius: EnglobedDesign.controlCornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedDesign.controlCornerRadius, style: .continuous)
                    .stroke(
                        isFocused ? EnglobedDesign.focus : EnglobedDesign.border,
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
