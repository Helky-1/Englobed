import EnglobeDCore
import StremioKit
import SwiftUI

/// Catalogue sélectionnable dans Découvrir (type → catalogue → filtre addon → extras).
struct DiscoverCatalogChoice: Identifiable, Hashable {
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
    /// Prochain `skip` brut : nombre de metas réellement reçues du service, pas le nombre d'items uniques affichés.
    @State private var rawOffset = 0
    /// Invalide toute opération en vol (reload/more) dès qu'une opération plus récente démarre ou que la vue se désactive.
    @State private var loadGeneration = 0
    @Bindable private var reachability = NetworkReachability.shared
    @Namespace private var discoverScope
    @FocusState private var focusedFilter: DiscoverFilterFocus?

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

    private var showsNoCatalog: Bool {
        started && !loading && catalogs.isEmpty && loadError == nil
    }

    private var showsEmptyCatalog: Bool {
        started && !loading && items.isEmpty && selectedCatalog != nil && loadError == nil && reachability.isOnline
    }

    var body: some View {
        ScrollView {
            RefontePageTitle(text: L("Discover"))
            if !reachability.isOnline && (!items.isEmpty || !catalogs.isEmpty) {
                EnglobedOfflineBanner(
                    message: L("You're offline. Check the network and try again."),
                    actionTitle: L("Try again"),
                    onAction: { Task { await reload() } }
                )
                .padding(.bottom, EnglobedDesign.space24)
            }
            if loadError != nil && catalogs.isEmpty {
                EnglobedMessageStateView(
                    kind: stateKind(phase),
                    message: stateMessage(phase),
                    actionTitle: L("Try again"),
                    onAction: { Task { started = false; await bootstrap() } }
                )
            } else if showsNoCatalog {
                EnglobedMessageStateView(
                    kind: stateKind(phase),
                    message: stateMessage(phase),
                    actionTitle: L("Try again"),
                    onAction: { Task { started = false; await bootstrap() } }
                )
            } else {
                DiscoverFiltersRow(
                    types: types,
                    selectedType: $selectedType,
                    catalogs: catalogsForSelection,
                    selectedCatalogID: $selectedCatalogID,
                    selectedCatalog: selectedCatalog,
                    addons: addonsForType,
                    selectedAddonID: $selectedAddonID,
                    selectedExtras: $selectedExtras,
                    focus: $focusedFilter
                )
                if items.isEmpty && (loading || !started) {
                    RefonteSkeletonGrid(width: gridWidth)
                } else if items.isEmpty && started && !loading {
                    if showsEmptyCatalog {
                        EnglobedMessageStateView(
                            kind: .empty,
                            message: L("This catalog returned nothing."),
                            actionTitle: L("Choose another catalog"),
                            onAction: { focusedFilter = .catalog },
                            secondaryActionTitle: L("Try again"),
                            onSecondaryAction: { Task { await reload() } }
                        )
                    } else {
                        EnglobedMessageStateView(
                            kind: stateKind(phase),
                            message: stateMessage(phase),
                            actionTitle: L("Try again"),
                            onAction: { Task { await reload() } }
                        )
                    }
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
        .onChange(of: isActive) { _, active in
            if !active {
                // Invalide les tâches non structurées (more, retry) : leurs réponses ne pourront plus publier.
                loadGeneration += 1
                loading = false
            }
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
        if let loadError { return loadError }
        if phase == .offline { return L("You're offline. Check the network and try again.") }
        return catalogs.isEmpty ? L("No catalog to show.") : L("This catalog returned nothing.")
    }

    /// Catalogue + extras actifs — un seul rechargement quand l’un des deux change.
    private var querySignature: String {
        let extras = selectedExtras
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "|")
        return "\(selectedCatalogID ?? "")|\(extras)"
    }

    /// Identité complète d’une requête : les paramètres réellement utilisés par l’appel réseau.
    /// Une réponse ne peut publier que si le contexte actif est toujours celui qui l’a produite.
    private struct QueryContext: Equatable {
        let catalog: DiscoverCatalogChoice
        let extras: [String: String]
    }

    private var activeQueryContext: QueryContext? {
        guard let selectedCatalog else { return nil }
        return QueryContext(catalog: selectedCatalog, extras: selectedExtras)
    }

    private func bootstrap() async {
        guard !started else { return }
        started = true
        loading = catalogs.isEmpty
        defer { loading = false }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard !Task.isCancelled else {
            // Annulation (désactivation de la place) : rollback pour qu'une réactivation relance bootstrap.
            started = false
            return
        }
        let addons = session.services.installed
        guard !addons.isEmpty else {
            loadError = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            return
        }
        catalogs = Self.buildCatalogs(from: addons)
        guard !catalogs.isEmpty else {
            loadError = nil
            return
        }
        loadError = nil
        types = Self.orderedTypes(from: catalogs)
        selectedType = types.first
        selectDefaultCatalog()
        applyDefaultExtras()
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
        guard let context = activeQueryContext else { return }
        // Un reload supplante toujours l'opération en vol : il incrémente la génération,
        // ce qui invalide les gardes de publication de l'ancienne opération.
        loadGeneration += 1
        let generation = loadGeneration
        // SWR : ne pas vider la grille tout de suite — remplacer dès la 1ʳᵉ page (souvent cache).
        rawOffset = 0
        exhausted = false
        loading = true
        defer { if generation == loadGeneration { loading = false } }
        let outcome = await session.services.catalogs.catalogPage(
            addonID: context.catalog.addonID,
            addonName: context.catalog.addonName,
            baseURL: context.catalog.baseURL,
            type: context.catalog.type,
            catalogID: context.catalog.catalogID,
            skip: 0,
            extras: context.extras
        )
        guard !Task.isCancelled, generation == loadGeneration, activeQueryContext == context else { return }
        switch outcome {
        case .failure(let failure):
            // Annulation jamais affichée ; un échec ne vaut pas catalogue vide. SWR : les items
            // déjà à l'écran sont conservés et l'erreur ne s'affiche que si la grille est vide.
            guard !failure.isCancellation else { return }
            loadError = reachability.isOnline
                ? L("This catalog couldn't be loaded. Try again.")
                : L("You're offline. Check the network and try again.")
            return
        case .success(let page):
            loadError = nil
            let mapped = StremioLibraryBridge.decorate(
                page.map { $0.asItem() },
                using: session.services.library
            )
            // Déduplication dans la page (première occurrence conservée) : les ForEach exigent des ids uniques.
            var seen = Set<String>()
            items = mapped.filter { seen.insert($0.id).inserted }
            // L'offset avance du brut reçu, pas du nombre d'items uniques affichés.
            rawOffset = page.count
            // Pas de taille de page supposée : seul un catalogue sans `skip` déclaré s'arrête après la 1ʳᵉ page.
            exhausted = page.isEmpty || !context.catalog.supportsSkip
        }
    }

    private func more() async {
        guard !loading, !exhausted, let context = activeQueryContext else { return }
        // La pagination n'incrémente pas la génération : elle appartient au contexte courant.
        // Un reload concurrent l'invalidera en incrémentant loadGeneration.
        let generation = loadGeneration
        let skip = rawOffset
        loading = true
        defer { if generation == loadGeneration { loading = false } }
        let outcome = await session.services.catalogs.catalogPage(
            addonID: context.catalog.addonID,
            addonName: context.catalog.addonName,
            baseURL: context.catalog.baseURL,
            type: context.catalog.type,
            catalogID: context.catalog.catalogID,
            skip: skip,
            extras: context.extras
        )
        guard !Task.isCancelled, generation == loadGeneration, activeQueryContext == context else { return }
        switch outcome {
        case .failure(let failure):
            // Une erreur de pagination ne vaut pas fin de catalogue : l'offset n'avance pas et
            // les résultats déjà affichés sont conservés (erreur discrète, non bloquante).
            guard !failure.isCancellation else { return }
            loadError = reachability.isOnline
                ? L("This catalog couldn't be loaded. Try again.")
                : L("You're offline. Check the network and try again.")
            return
        case .success(let page):
            loadError = nil
            if page.isEmpty {
                exhausted = true
                return
            }
            let mapped = StremioLibraryBridge.decorate(
                page.map { $0.asItem() },
                using: session.services.library
            )
            // Déduplication par id stable (identité propre à l'addon du catalogue, source unique de la requête) :
            // dans la page et contre l'existant, en préservant la première occurrence.
            var seen = Set(items.map(\.id))
            var added = 0
            for item in mapped where seen.insert(item.id).inserted {
                items.append(item)
                added += 1
            }
            rawOffset += page.count
            // Page sans aucun nouvel item : garde-fou contre les boucles (addon qui ignore `skip`
            // ou doublons complets), en plus de la fin réelle signalée par une page vide.
            if added == 0 || !context.catalog.supportsSkip {
                exhausted = true
            }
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
