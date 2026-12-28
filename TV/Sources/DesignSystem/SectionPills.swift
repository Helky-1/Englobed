import SwiftUI

struct SectionPills: View {
    struct Item: Identifiable, Hashable {
        let id: String
        let title: String
        var isEnabled = true
    }

    let items: [Item]
    let selectedID: String?
    var selectionColor: Color = EnglobedTheme.Design.accent
    let onSelect: (String) -> Void

    var body: some View {
        ZStack {
            Color.clear.englobedGlass(shape: Capsule())
            HStack(spacing: EnglobedTheme.Design.space8) {
                ForEach(items) { item in
                    Button(action: { onSelect(item.id) }) {
                        HStack(spacing: EnglobedTheme.Design.space8) {
                            if item.id == selectedID {
                                Image(systemName: "checkmark")
                                    .font(EnglobedTheme.Design.icon(30, .semibold))
                            }
                            Text(item.title)
                                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                                .fixedSize(horizontal: false, vertical: true)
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
                    .disabled(!item.isEnabled)
                    .accessibilityAddTraits(item.id == selectedID ? [.isSelected] : [])
                }
            }
            .padding(6)
        }
        .accessibilityElement(children: .contain)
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
    SectionPills(items: refontePreviewPills, selectedID: "home", onSelect: { _ in })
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
