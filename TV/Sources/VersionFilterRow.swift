import SwiftUI

struct VersionFilterRow: View {
    let id: String
    let title: String
    let count: Int
    let isSelected: Bool
    let focusedID: FocusState<String?>.Binding
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: EnglobedDesign.space16) {
                Text(title)
                    .font(EnglobedDesign.font(.body, .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(count)")
                    .font(EnglobedDesign.font(.body, .medium))
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, EnglobedDesign.space24)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedDesign.controlCornerRadius),
                appearance: .plain,
                isSelected: isSelected,
                showsBorder: false
            )
        )
        .focused(focusedID, equals: id)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(L("Sources: %ld", count)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
