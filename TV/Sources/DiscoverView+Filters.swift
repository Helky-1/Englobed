import StremioKit
import SwiftUI

enum DiscoverFilterFocus: Hashable {
    case type
    case catalog
    case addon
    case extra(String)
}

struct DiscoverFilterOption<Value: Hashable>: Identifiable {
    let id: String
    let title: String
    let value: Value
}

struct DiscoverFilterMenu<Value: Hashable>: View {
    let title: String
    let options: [DiscoverFilterOption<Value>]
    @Binding var selection: Value
    let focus: FocusState<DiscoverFilterFocus?>.Binding
    let focusID: DiscoverFilterFocus

    private var selectedTitle: String {
        options.first { $0.value == selection }?.title ?? ""
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options) { option in
                    Text(option.title)
                        .tag(option.value)
                }
            }
        } label: {
            HStack(alignment: .center, spacing: EnglobedTheme.Design.space8) {
                Text("\(title) :")
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(selectedTitle)
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 420, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(EnglobedTheme.Design.font(.body, .semibold))
            }
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.vertical, EnglobedTheme.Design.space16)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .capsule,
                appearance: .glass,
                showsBorder: false
            )
        )
        .focused(focus, equals: focusID)
        .accessibilityLabel(Text("\(title), \(selectedTitle)"))
        .id(focusID)
    }
}

struct DiscoverFiltersRow: View {
    let types: [String]
    @Binding var selectedType: String?
    let catalogs: [DiscoverCatalogChoice]
    @Binding var selectedCatalogID: String?
    let selectedCatalog: DiscoverCatalogChoice?
    let addons: [(id: String, name: String)]
    @Binding var selectedAddonID: String?
    @Binding var selectedExtras: [String: String]
    let focus: FocusState<DiscoverFilterFocus?>.Binding

    private var typeOptions: [DiscoverFilterOption<String?>] {
        types.map {
            DiscoverFilterOption<String?>(
                id: "type:\($0)",
                title: discoverTypeTitle($0),
                value: $0
            )
        }
    }

    private var catalogOptions: [DiscoverFilterOption<String?>] {
        catalogs.map {
            DiscoverFilterOption<String?>(
                id: $0.id,
                title: $0.title(showingAddon: selectedAddonID == nil),
                value: $0.id
            )
        }
    }

    private var addonOptions: [DiscoverFilterOption<String?>] {
        var options = [DiscoverFilterOption<String?>(id: "all", title: L("All"), value: nil)]
        options.append(contentsOf: addons.map {
            DiscoverFilterOption<String?>(id: $0.id, title: $0.name, value: $0.id)
        })
        return options
    }

    private var catalogSelection: Binding<String?> {
        Binding(
            get: { selectedCatalogID ?? selectedCatalog?.id },
            set: { selectedCatalogID = $0 }
        )
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                DiscoverFilterMenu(
                    title: L("Type"),
                    options: typeOptions,
                    selection: $selectedType,
                    focus: focus,
                    focusID: .type
                )
                DiscoverFilterMenu(
                    title: L("Catalog"),
                    options: catalogOptions,
                    selection: catalogSelection,
                    focus: focus,
                    focusID: .catalog
                )
                if addons.count > 1 {
                    DiscoverFilterMenu(
                        title: L("Addon"),
                        options: addonOptions,
                        selection: $selectedAddonID,
                        focus: focus,
                        focusID: .addon
                    )
                }
                if let selectedCatalog {
                    ForEach(selectedCatalog.filters, id: \.name) { filter in
                        DiscoverFilterMenu(
                            title: discoverFilterTitle(filter.name),
                            options: filterOptions(filter),
                            selection: extraSelection(for: filter.name),
                            focus: focus,
                            focusID: .extra(filter.name)
                        )
                    }
                }
            }
        }
        .scrollClipDisabled()
        .padding(.vertical, EnglobedTheme.Design.space16)
        .focusSection()
        .defaultFocus(focus, .type)
    }

    private func filterOptions(_ filter: AddonExtra) -> [DiscoverFilterOption<String?>] {
        var options: [DiscoverFilterOption<String?>] = []
        if filter.isRequired != true {
            options.append(DiscoverFilterOption<String?>(id: "all", title: L("All"), value: nil))
        }
        options.append(contentsOf: (filter.options ?? []).map {
            DiscoverFilterOption<String?>(id: "value:\($0)", title: $0, value: $0)
        })
        return options
    }

    private func extraSelection(for name: String) -> Binding<String?> {
        Binding(
            get: { selectedExtras[name] },
            set: { value in
                if let value {
                    selectedExtras[name] = value
                } else {
                    selectedExtras.removeValue(forKey: name)
                }
            }
        )
    }
}

private func discoverTypeTitle(_ type: String) -> String {
    switch type.lowercased() {
    case "movie": return L("Movies")
    case "series": return L("Shows")
    case "channel", "tv": return L("Channels")
    default:
        return type.prefix(1).uppercased() + type.dropFirst()
    }
}

private func discoverFilterTitle(_ name: String) -> String {
    name.prefix(1).uppercased() + name.dropFirst()
}
