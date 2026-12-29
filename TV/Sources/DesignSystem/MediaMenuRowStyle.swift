import SwiftUI

struct MediaMenuRowStyle: ButtonStyle {
    var isSelected = false
    var cornerRadius: CGFloat = EnglobedDesign.rowCornerRadius

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(EnglobedDesign.font(.body, .medium))
                .foregroundStyle(EnglobedDesign.primaryText)
                .padding(.horizontal, EnglobedDesign.space16)
                .frame(maxWidth: .infinity, minHeight: EnglobedDesign.controlHeight, alignment: .leading)
                .background(
                    focused
                        ? EnglobedDesign.opaqueSurface
                        : (isSelected
                            ? (reduceTransparency
                                ? EnglobedDesign.opaqueSurface
                                : EnglobedDesign.accent.opacity(EnglobedDesign.selectionOpacity))
                            : EnglobedDesign.opaqueSurface),
                    in: .rect(cornerRadius: cornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(isSelected ? EnglobedDesign.accent : EnglobedDesign.border, lineWidth: 1)
                }
                .mediaFocus(.row, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
