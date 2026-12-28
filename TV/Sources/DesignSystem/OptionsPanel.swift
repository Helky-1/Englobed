import SwiftUI

struct OptionsPanel<Content: View>: View {
    let title: String
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.onDismiss = onDismiss
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.englobedGlass(
                shape: RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous)
            )
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                Text(title)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(EnglobedTheme.Design.space40)
        }
        .frame(width: 800)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .focusSection()
        .onExitCommand(perform: onDismiss)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

#if DEBUG
#Preview("Options") {
    OptionsPanel(title: RefonteDemoData.information, onDismiss: {}) {
        ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
        ListRow(title: RefonteDemoData.secondTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
    }
    .frame(height: 520)
    .background(EnglobedTheme.Design.background)
}

#Preview("Vide") {
    OptionsPanel(title: RefonteDemoData.information, onDismiss: {}) {
        EnglobedMessageStateView(kind: .empty, message: RefonteDemoData.empty)
    }
    .frame(height: 520)
    .background(EnglobedTheme.Design.background)
}
#endif
