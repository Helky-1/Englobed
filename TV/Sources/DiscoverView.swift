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

    var body: some View {
        ScrollView {
            PageTitle(text: L("Discover"))
            if loadError != nil && catalogs.isEmpty {
                ContentStateView(
                    phase: phase,
                    errorMessage: loadError,
                    emptyMessage: L("Nothing in this library."),
                    onRetry: { Task { started = false; await bootstrap() } }
                ) { EmptyView() }
            } else {
                typeBar
                catalogBar
                addonBar
                filterBars
                if items.isEmpty && (loading || !started) {
                    ContentSkeletonGrid(count: 12, style: .poster)
                } else if items.isEmpty && started && !loading {
                    ContentStateView(
                        phase: ScreenContentState.phase(
                            isOffline: !reachability.isOnline,
                            hasContent: false,
                            isLoading: false,
                            error: loadError
                        ),
                        errorMessage: loadError,
                        emptyMessage: L("Nothing in this library."),
                        onRetry: { Task { await reload() } }
                    ) { EmptyView() }
                } else {
                    PosterGrid(items: items) { Task { await more() } }
                    if loading { ProgressView().padding() }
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

    /// Catalogue + extras actifs — un seul rechargement quand l’un des deux change.
    private var querySignature: String {
        let extras = selectedExtras
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "|")
        return "\(selectedCatalogID ?? "")|\(extras)"
    }

    private var typeBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(8)) {
                ForEach(types, id: \.self) { type in
                    Button(discoverTypeTitle(type)) {
                        selectedType = type
                    }
                    .buttonStyle(UnifiedPillStyle(current: selectedType?.caseInsensitiveCompare(type) == .orderedSame))
                    .prefersDefaultFocus(type == selectedType || (selectedType == nil && type == types.first), in: discoverScope)
                }
            }
            .pagePadding()
            .padding(.vertical, Theme.px(8))
        }
        .scrollClipDisabled()
        .focusSection()
    }

    private var catalogBar: some View {
        let showAddonInTitle = selectedAddonID == nil
        return ScrollView(.horizontal) {
            HStack(spacing: Theme.px(8)) {
                ForEach(catalogsForSelection) { catalog in
                    Button(catalog.title(showingAddon: showAddonInTitle)) {
                        selectedCatalogID = catalog.id
                    }
                    .buttonStyle(UnifiedPillStyle(current: selectedCatalogID == catalog.id))
                }
            }
            .pagePadding()
            .padding(.vertical, Theme.px(8))
        }
        .scrollClipDisabled()
        .focusSection()
    }

    @ViewBuilder
    private var addonBar: some View {
        let addons = addonsForType
        if addons.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: Theme.px(8)) {
                    Text(L("Addon"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(Theme.gray400)
                        .padding(.trailing, Theme.px(4))
                    Button(L("All")) {
                        selectedAddonID = nil
                    }
                    .buttonStyle(UnifiedPillStyle(current: selectedAddonID == nil))
                    ForEach(addons, id: \.id) { addon in
                        Button(addon.name) {
                            selectedAddonID = addon.id
                        }
                        .buttonStyle(UnifiedPillStyle(current: selectedAddonID == addon.id))
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
            .focusSection()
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
        return ScrollView(.horizontal) {
            HStack(spacing: Theme.px(8)) {
                Text(discoverFilterTitle(filter.name))
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(Theme.gray400)
                    .padding(.trailing, Theme.px(4))
                if !required {
                    Button(L("All")) {
                        selectedExtras.removeValue(forKey: filter.name)
                    }
                    .buttonStyle(UnifiedPillStyle(current: current == nil))
                }
                ForEach(options, id: \.self) { option in
                    Button(option) {
                        selectedExtras[filter.name] = option
                    }
                    .buttonStyle(UnifiedPillStyle(current: current == option))
                }
            }
            .pagePadding()
            .padding(.vertical, Theme.px(8))
        }
        .scrollClipDisabled()
        .focusSection()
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
