import SwiftUI

struct SectionPills: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        var isEnabled = true
        var accessorySystemImage: String? = nil
        var accessibilityLabel: String? = nil
        var menuActions: [ActionMenu.Item] = []
    }

    let items: [Item]
    let selectedID: String?
    var selectionColor: Color = EnglobedTheme.Design.accent
    var prefersSelectedFocus = false
    var defaultFocusID: String? = nil
    var onFocusChange: ((String, Bool) -> Void)? = nil
    let onSelect: (String) -> Void

    @Namespace private var scope
    @FocusState private var focusedID: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: EnglobedTheme.Design.space8) {
                ForEach(items) { item in
                    pill(item)
                }
            }
            .padding(6)
            .background { Color.clear.englobedGlass(shape: Capsule()) }
            .glassEffectTransition(.materialize)
        }
        .scrollClipDisabled()
        .focusScope(scope)
        .onChange(of: focusedID) { oldValue, newValue in
            if let oldValue { onFocusChange?(oldValue, false) }
            if let newValue { onFocusChange?(newValue, true) }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func pill(_ item: Item) -> some View {
        let button = Button(action: { onSelect(item.id) }) {
            HStack(spacing: EnglobedTheme.Design.space8) {
                if item.id == selectedID {
                    Image(systemName: "checkmark")
                        .font(EnglobedTheme.Design.icon(30, .semibold))
                }
                Text(item.title)
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .lineLimit(1)
                    .fixedSize()
                if let accessorySystemImage = item.accessorySystemImage {
                    Image(systemName: accessorySystemImage)
                        .font(EnglobedTheme.Design.icon(30, .semibold))
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 13)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .capsule,
                appearance: .plain,
                isSelected: item.id == selectedID,
                selectionColor: selectionColor,
                showsBorder: false
            )
        )
        .focused($focusedID, equals: item.id)
        .disabled(!item.isEnabled)
        .prefersDefaultFocus(
            item.id == (defaultFocusID ?? (prefersSelectedFocus ? selectedID : nil)),
            in: scope
        )
        .accessibilityLabel(Text(item.accessibilityLabel ?? item.title))
        .accessibilityAddTraits(item.id == selectedID ? [.isSelected] : [])

        if item.menuActions.isEmpty {
            button
        } else {
            let menuButton = button.contextMenu {
                ForEach(item.menuActions) { action in
                    Button(action: action.action) {
                        if let systemImage = action.systemImage {
                            Label(action.title, systemImage: systemImage)
                        } else {
                            Text(action.title)
                        }
                    }
                    .disabled(!action.isEnabled)
                }
            }
            applyingAccessibilityActions(to: menuButton, actions: item.menuActions)
        }
    }

    private func applyingAccessibilityActions(to content: some View, actions: [ActionMenu.Item]) -> AnyView {
        var result = AnyView(content)
        for action in actions {
            result = AnyView(
                result.accessibilityAction(named: Text(action.title)) {
                    action.action()
                }
            )
        }
        return result
    }
}

#if DEBUG
private let refontePreviewPills = [
    SectionPills.Item(id: "home", title: RefonteDemoData.home),
    SectionPills.Item(id: "discover", title: RefonteDemoData.discover),
    SectionPills.Item(id: "search", title: RefonteDemoData.search),
    SectionPills.Item(id: "library", title: RefonteDemoData.library)
]

#Preview("Repos") {
    SectionPills(items: refontePreviewPills, selectedID: nil, onSelect: { _ in })
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Sélection") {
    SectionPills(items: refontePreviewPills, selectedID: "home", prefersSelectedFocus: true, onSelect: { _ in })
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    SectionPills(
        items: refontePreviewPills.map { $0.id == "search" ? SectionPills.Item(id: $0.id, title: $0.title, isEnabled: false) : $0 },
        selectedID: "home",
        onSelect: { _ in }
    )
    .padding()
    .background(EnglobedTheme.Design.background)
}
#endif
