import EnglobeDCore
import StremioKit
import SwiftUI

/// Catalogue sélectionnable dans Découvrir (type → catalogue → filtre addon → extras).
private struct DiscoverCatalogChoice: Identifiable, Hashable {
    var id: String
    var addonID: String
    var addonName: String
    var catalogName: String
    var baseURL: String
    var type: String
    var catalogID: String
    var filters: [AddonExtra]
    var supportsSkip: Bool

    func title(showingAddon: Bool) -> String {
        showingAddon ? "\(catalogName) · \(addonName)" : catalogName
    }
}

/// Page Découvrir : type → catalogue → filtre addon → filtres `extra` du manifeste → grille paginée.
struct DiscoverView: View {
    @Environment(Session.self) private var session
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.cardChrome) private var chrome

    @State private var types: [String] = []
    @State private var catalogs: [DiscoverCatalogChoice] = []
    @State private var selectedType: String?
    @State private var selectedAddonID: String?
    @State private var selectedCatalogID: String?
    @State private var selectedExtras: [String: String] = [:]
    @State private var items: [Item] = []
    @State private var loading = false
    @State private var started = false
    @State private var exhausted = false
    @State private var loadError: String?
    @Bindable private var reachability = NetworkReachability.shared
    @Namespace private var discoverScope

    private var phase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: !items.isEmpty || (!catalogs.isEmpty && loadError == nil && started),
            isLoading: (loading || !started) && items.isEmpty && catalogs.isEmpty,
            error: loadError
        )
    }

    private var catalogsForType: [DiscoverCatalogChoice] {
        guard let selectedType else { return [] }
        return catalogs.filter { $0.type.caseInsensitiveCompare(selectedType) == .orderedSame }
    }

    private var addonsForType: [(id: String, name: String)] {
        var seen = Set<String>()
        var list: [(id: String, name: String)] = []
        for catalog in catalogsForType {
            if seen.insert(catalog.addonID).inserted {
                list.append((catalog.addonID, catalog.addonName))
            }
        }
        return list
    }

    private var catalogsForSelection: [DiscoverCatalogChoice] {
        guard let selectedAddonID else { return catalogsForType }
        return catalogsForType.filter { $0.addonID == selectedAddonID }
    }

    private var selectedCatalog: DiscoverCatalogChoice? {
        catalogsForSelection.first { $0.id == selectedCatalogID } ?? catalogsForSelection.first
    }

    private var gridWidth: CGFloat { PosterLink.width(chrome.posterSize) }

    var body: some View {
        ScrollView {
            RefontePageTitle(text: L("Discover"))
            if !reachability.isOnline && (!items.isEmpty || !catalogs.isEmpty) {
                EnglobedOfflineBanner(
                    message: L("You're offline. Check the network and try again."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await reload() } }
                )
                .padding(.bottom, EnglobedTheme.Design.space24)
            }
            if loadError != nil && catalogs.isEmpty {
                EnglobedMessageStateView(
                    kind: stateKind(phase),
                    message: stateMessage(phase),
                    actionTitle: L("Try again"),
                    onAction: { Task { started = false; await bootstrap() } }
                )
            } else {
                typeBar
                catalogBar
                addonBar
                filterBars
                if items.isEmpty && (loading || !started) {
                    RefonteSkeletonGrid(width: gridWidth)
                } else if items.isEmpty && started && !loading {
                    EnglobedMessageStateView(
                        kind: stateKind(phase),
                        message: stateMessage(phase),
                        actionTitle: L("Try again"),
                        onAction: { Task { await reload() } }
                    )
                } else {
                    PosterGrid(items: items) { Task { await more() } }
                    if loading {
                        RefonteSkeletonGrid(count: 4, width: gridWidth)
                    }
                }
            }
        }
        .edgeToEdge()
        .focusScope(discoverScope)
        .task(id: isActive) {
            guard isActive else { return }
            await bootstrap()
        }
        .onChange(of: selectedType) { _, _ in
            selectedAddonID = nil
            selectDefaultCatalog()
            applyDefaultExtras()
        }
        .onChange(of: selectedAddonID) { _, _ in
            selectDefaultCatalog()
            applyDefaultExtras()
        }
        .onChange(of: selectedCatalogID) { _, _ in
            applyDefaultExtras()
        }
        .task(id: "\(querySignature)|\(isActive)") {
            guard isActive, selectedCatalogID != nil else { return }
            await reload()
        }
    }

    private func stateKind(_ phase: ContentPhase) -> EnglobedMessageStateView.Kind {
        switch phase {
        case .offline: return .offline
        case .error: return .error
        default: return .empty
        }
    }

    private func stateMessage(_ phase: ContentPhase) -> String {
        loadError ?? (phase == .offline
            ? L("You're offline. Check the network and try again.")
            : L("Nothing in this library."))
    }

    private func pills(
        _ label: String? = nil,
        items: [SectionPills.Item],
        selectedID: String?,
        prefersSelectedFocus: Bool = false,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            if let label {
                Text(label)
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                SectionPills(
                    items: items,
                    selectedID: selectedID,
                    prefersSelectedFocus: prefersSelectedFocus,
                    onSelect: onSelect
                )
                .padding(.vertical, EnglobedTheme.Design.space8)
            }
            .scrollClipDisabled()
            .focusSection()
        }
        .padding(.bottom, EnglobedTheme.Design.space8)
    }

    private var typeBar: some View {
        pills(
            items: types.map { SectionPills.Item(id: $0, title: discoverTypeTitle($0)) },
            selectedID: selectedType,
            prefersSelectedFocus: true,
            onSelect: { selectedType = $0 }
        )
    }

    private var catalogBar: some View {
        let showAddonInTitle = selectedAddonID == nil
        return pills(
            items: catalogsForSelection.map {
                SectionPills.Item(id: $0.id, title: $0.title(showingAddon: showAddonInTitle))
            },
            selectedID: selectedCatalog?.id,
            onSelect: { selectedCatalogID = $0 }
        )
    }

    @ViewBuilder
    private var addonBar: some View {
        let addons = addonsForType
        if addons.count > 1 {
            pills(
                L("Addon"),
                items: [SectionPills.Item(id: "", title: L("All"))] + addons.map {
                    SectionPills.Item(id: $0.id, title: $0.name)
                },
                selectedID: selectedAddonID ?? "",
                onSelect: { selectedAddonID = $0.isEmpty ? nil : $0 }
            )
        }
    }

    @ViewBuilder
    private var filterBars: some View {
        if let catalog = selectedCatalog {
            ForEach(catalog.filters, id: \.name) { filter in
                filterBar(filter)
            }
        }
    }

    private func filterBar(_ filter: AddonExtra) -> some View {
        let options = filter.options ?? []
        let required = filter.isRequired == true
        let current = selectedExtras[filter.name]
        let all = SectionPills.Item(id: "", title: L("All"))
        let items = (required ? [] : [all]) + options.map {
            SectionPills.Item(id: $0, title: $0)
        }
        return pills(
            discoverFilterTitle(filter.name),
            items: items,
            selectedID: current ?? "",
            onSelect: { id in
                if id.isEmpty {
                    selectedExtras.removeValue(forKey: filter.name)
                } else {
                    selectedExtras[filter.name] = id
                }
            }
        )
    }

    /// Catalogue + extras actifs — un seul rechargement quand l’un des deux change.
    private var querySignature: String {
        let extras = selectedExtras
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "|")
        return "\(selectedCatalogID ?? "")|\(extras)"
    }

    private func bootstrap() async {
        guard !started else { return }
        started = true
        loading = catalogs.isEmpty
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard !Task.isCancelled else { return }
        let addons = session.services.installed
        guard !addons.isEmpty else {
            loadError = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            loading = false
            return
        }
        catalogs = Self.buildCatalogs(from: addons)
        guard !catalogs.isEmpty else {
            loadError = L("Nothing in this library.")
            loading = false
            return
        }
        loadError = nil
        types = Self.orderedTypes(from: catalogs)
        selectedType = types.first
        selectDefaultCatalog()
        applyDefaultExtras()
        loading = false
    }

    private func selectDefaultCatalog() {
        let list = catalogsForSelection
        if let selectedCatalogID, list.contains(where: { $0.id == selectedCatalogID }) {
            return
        }
        selectedCatalogID = list.first?.id
    }

    private func applyDefaultExtras() {
        guard let catalog = selectedCatalog else {
            selectedExtras = [:]
            return
        }
        var next: [String: String] = [:]
        for filter in catalog.filters where filter.isRequired == true {
            if let first = filter.options?.first {
                next[filter.name] = first
            }
        }
        // Conserve les choix encore valides pour ce catalogue.
        for filter in catalog.filters {
            if let kept = selectedExtras[filter.name],
               (filter.options ?? []).contains(kept) {
                next[filter.name] = kept
            }
        }
        selectedExtras = next
    }

    private func reload() async {
        exhausted = false
        // SWR : ne pas vider la grille tout de suite — remplacer dès la 1ʳᵉ page (souvent cache).
        guard !loading, let catalog = selectedCatalog else { return }
        let catalogID = catalog.id
        loading = true
        defer { loading = false }
        let page = await session.services.catalogs.catalogPage(
            baseURL: catalog.baseURL,
            type: catalog.type,
            catalogID: catalog.catalogID,
            skip: 0,
            extras: selectedExtras
        )
        guard !Task.isCancelled, selectedCatalog?.id == catalogID else { return }
        if page.isEmpty {
            items = []
            exhausted = true
            return
        }
        let mapped = StremioLibraryBridge.decorate(
            page.map { $0.asItem() },
            using: session.services.library
        )
        items = mapped
        exhausted = !catalog.supportsSkip || page.count < 20
    }

    private func more() async {
        guard !loading, !exhausted, let catalog = selectedCatalog else { return }
        let catalogID = catalog.id
        let skip = items.count
        loading = true
        defer { loading = false }
        let page = await session.services.catalogs.catalogPage(
            baseURL: catalog.baseURL,
            type: catalog.type,
            catalogID: catalog.catalogID,
            skip: skip,
            extras: selectedExtras
        )
        guard !Task.isCancelled, selectedCatalog?.id == catalogID else { return }
        if page.isEmpty {
            exhausted = true
            return
        }
        let mapped = StremioLibraryBridge.decorate(
            page.map { $0.asItem() },
            using: session.services.library
        )
        items.append(contentsOf: mapped.filter { new in !items.contains { $0.id == new.id } })
        if !catalog.supportsSkip || page.count < 20 {
            exhausted = true
        }
    }

    private static func buildCatalogs(from addons: [InstalledAddon]) -> [DiscoverCatalogChoice] {
        var result: [DiscoverCatalogChoice] = []
        for addon in addons {
            for catalog in addon.manifest.catalogs ?? [] where catalog.isDiscoverEligible {
                result.append(
                    DiscoverCatalogChoice(
                        id: "\(addon.id):\(catalog.catalogKey)",
                        addonID: addon.id,
                        addonName: addon.manifest.name,
                        catalogName: catalog.name ?? catalog.id,
                        baseURL: addon.baseURL,
                        type: catalog.type,
                        catalogID: catalog.id,
                        filters: catalog.discoverFilters,
                        supportsSkip: catalog.supportsSkip
                    )
                )
            }
        }
        return result
    }

    private static func orderedTypes(from catalogs: [DiscoverCatalogChoice]) -> [String] {
        let preferred = ["movie", "series", "channel", "tv", "anime"]
        var seen = Set<String>()
        var ordered: [String] = []
        for key in preferred {
            if catalogs.contains(where: { $0.type.caseInsensitiveCompare(key) == .orderedSame }),
               seen.insert(key.lowercased()).inserted {
                if let actual = catalogs.first(where: { $0.type.caseInsensitiveCompare(key) == .orderedSame })?.type {
                    ordered.append(actual)
                }
            }
        }
        for catalog in catalogs {
            let lower = catalog.type.lowercased()
            if seen.insert(lower).inserted {
                ordered.append(catalog.type)
            }
        }
        return ordered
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
