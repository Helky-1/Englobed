import SwiftUI

struct MediaMenuRowStyle: ButtonStyle {
    var isSelected = false
    var cornerRadius: CGFloat = EnglobedTheme.Design.rowCornerRadius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(EnglobedTheme.Design.font(.body, .medium))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .padding(.horizontal, EnglobedTheme.Design.space16)
                .frame(maxWidth: .infinity, minHeight: EnglobedTheme.Design.controlHeight, alignment: .leading)
                .background(
                    focused
                        ? EnglobedTheme.Design.opaqueSurface
                        : (isSelected
                            ? (reduceTransparency
                                ? EnglobedDesign.opaqueSurface
                                : EnglobedDesign.accent.opacity(EnglobedDesign.selectionOpacity))
                            : EnglobedTheme.Design.opaqueSurface),
                    in: .rect(cornerRadius: cornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(isSelected ? EnglobedTheme.Design.accent : EnglobedTheme.Design.border, lineWidth: 1)
                }
                .mediaFocus(.row, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
