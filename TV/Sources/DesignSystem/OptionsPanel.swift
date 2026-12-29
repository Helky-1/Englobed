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
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(title)
                .font(EnglobedDesign.font(.title3, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(EnglobedDesign.space40)
        .background {
            Color.clear.englobedGlass(
                shape: RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius, style: .continuous)
            )
        }
        .glassEffectTransition(.materialize)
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
    .background(EnglobedDesign.background)
}

#Preview("Vide") {
    OptionsPanel(title: RefonteDemoData.information, onDismiss: {}) {
        EnglobedMessageStateView(kind: .empty, message: RefonteDemoData.empty)
    }
    .frame(height: 520)
    .background(EnglobedDesign.background)
}
#endif
