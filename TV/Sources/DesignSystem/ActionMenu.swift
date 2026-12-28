import SwiftUI

struct ActionMenu: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        let systemImage: String?
        var isEnabled = true
        let action: () -> Void
    }

    let title: String
    let systemImage: String
    let items: [Item]
    var isEnabled = true

    var body: some View {
        Menu {
            ForEach(items) { item in
                Button(action: item.action) {
                    if let systemImage = item.systemImage {
                        Label(item.title, systemImage: systemImage)
                    } else {
                        Text(item.title)
                    }
                }
                .disabled(!item.isEnabled)
            }
        } label: {
            Label(title, systemImage: systemImage)
                .font(EnglobedTheme.Design.font(.body, .semibold))
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.vertical, EnglobedTheme.Design.space16)
        }
        .buttonStyle(.bordered)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
    }
}

#if DEBUG
private let refontePreviewMenuItems = [
    ActionMenu.Item(id: "info", title: RefonteDemoData.information, systemImage: "info.circle", action: {}),
    ActionMenu.Item(id: "later", title: RefonteDemoData.watchLater, systemImage: "bookmark", action: {}),
    ActionMenu.Item(id: "disabled", title: RefonteDemoData.disabled, systemImage: nil, isEnabled: false, action: {})
]

#Preview("Menu") {
    ActionMenu(title: RefonteDemoData.more, systemImage: "ellipsis.circle", items: refontePreviewMenuItems)
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    ActionMenu(title: RefonteDemoData.more, systemImage: "ellipsis.circle", items: refontePreviewMenuItems, isEnabled: false)
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
