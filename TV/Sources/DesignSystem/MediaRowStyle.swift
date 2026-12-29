import SwiftUI

struct MediaRowStyle: ButtonStyle {
    var cornerRadius: CGFloat = EnglobedDesign.rowCornerRadius

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                EnglobedDesign.opaqueSurface,
                in: .rect(cornerRadius: cornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(EnglobedDesign.border, lineWidth: 1)
            }
            .mediaFocus(.row, cornerRadius: cornerRadius)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}
