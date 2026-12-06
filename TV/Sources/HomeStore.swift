import SwiftUI

/// Catalogue Accueil connu avant le réseau : même id et même titre que la rangée réelle.
struct HomeCatalogPlaceholder: Identifiable, Equatable {
    var id: String
    var title: String
    var wide: Bool
}

/// Home snapshot kept at app scope so theme remounts / brief view teardown do not blank the screen.
@MainActor
final class HomeStore: ObservableObject {
    @Published var resume: [Item] = []
    @Published var nextUp: [Item] = []
    @Published var upcoming: [Item] = []
    @Published var channels: [Item] = []
    @Published var airing: [String: Item] = [:]
    @Published var libraries: [HomeRow] = []
    /// Catalogues Accueil attendus (manifestes déjà connus), dans l’ordre des vraies rangées.
    /// Vidé quand le flux se termine, pour ne pas laisser un squelette orphelin.
    @Published var catalogPlaceholders: [HomeCatalogPlaceholder] = []
    @Published var loading = true
    @Published var error: String?
    var catalogsLoadedAt: Date?
    var loadGeneration = 0
    /// Rangée IPTV de l’Accueil : une seule tâche, annulée à chaque `loadGeneration`.
    var iptvHomeTask: Task<Void, Never>?

    var hasContent: Bool {
        !libraries.isEmpty || !resume.isEmpty || !nextUp.isEmpty
    }

    func setCatalogPlaceholders(_ rows: [HomeCatalogPlaceholder], generation: Int) {
        guard generation == loadGeneration else { return }
        catalogPlaceholders = rows
    }

    /// Invalide les écritures de la génération précédente, y compris la rangée IPTV.
    @discardableResult
    func advanceLoadGeneration() -> Int {
        iptvHomeTask?.cancel()
        iptvHomeTask = nil
        loadGeneration += 1
        return loadGeneration
    }

    func clear() {
        advanceLoadGeneration()
        resume = []
        nextUp = []
        upcoming = []
        channels = []
        airing = [:]
        libraries = []
        catalogPlaceholders = []
        loading = true
        error = nil
        catalogsLoadedAt = nil
    }
}
