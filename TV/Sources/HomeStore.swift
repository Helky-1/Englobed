import Observation
import StremioKit
import SwiftUI

/// Catalogue Accueil connu avant le réseau : même id et même titre que la rangée réelle.
struct HomeCatalogPlaceholder: Identifiable, Equatable {
    var id: String
    var title: String
    var wide: Bool
    /// Échec / vide : slot gardé (focus stable) sans squelette infini.
    var unavailable: Bool = false
}

/// Home snapshot kept at app scope so theme remounts / brief view teardown do not blank the screen.
@Observable
@MainActor
final class HomeStore {
    var resume: [Item] = []
    var nextUp: [Item] = []
    var upcoming: [Item] = []
    var libraries: [HomeRow] = []
    /// Catalogues Accueil attendus (manifestes déjà connus), dans l’ordre des vraies rangées.
    /// Vidé quand le flux se termine, pour ne pas laisser un squelette orphelin.
    var catalogPlaceholders: [HomeCatalogPlaceholder] = []
    var loading = true
    var error: String?
    /// Dernier rapport diagnostic Accueil (Settings → Données).
    var catalogRowsReport: [HomeRowReportLine] = []

    /// Hors Observation : ne doit pas invalider les vues Accueil à chaque tick interne.
    @ObservationIgnored var catalogsLoadedAt: Date?
    @ObservationIgnored var loadGeneration = 0
    /// Flux catalogues : annulé avec la génération (ne survit pas à un second `load`).
    @ObservationIgnored var catalogsTask: Task<[(order: Int, row: HomeRow)], Never>?
    /// Retour premier plan : une seule tâche, la précédente est annulée.
    @ObservationIgnored var foregroundRefreshTask: Task<Void, Never>?

    /// Placeholders comptent : permet `HomeRowsStack` progressif sans attendre library.pull.
    var hasContent: Bool {
        !libraries.isEmpty || !resume.isEmpty || !nextUp.isEmpty || !catalogPlaceholders.isEmpty
    }

    /// Texte prêt pour `DiagnosticLogScroll`.
    var catalogRowsReportText: String {
        HomeRowsReport.text(from: catalogRowsReport)
    }

    func setCatalogPlaceholders(_ rows: [HomeCatalogPlaceholder], generation: Int) {
        guard generation == loadGeneration else { return }
        catalogPlaceholders = rows
    }

    func setCatalogRowsReport(_ lines: [HomeRowReportLine], generation: Int) {
        guard generation == loadGeneration else { return }
        catalogRowsReport = lines
    }

    /// Marque un slot terminé sans metas (pas de retrait d’id → pas de saut de focus).
    func markCatalogUnavailable(id: String, generation: Int) {
        guard generation == loadGeneration else { return }
        guard let idx = catalogPlaceholders.firstIndex(where: { $0.id == id }) else { return }
        guard !catalogPlaceholders[idx].unavailable else { return }
        catalogPlaceholders[idx].unavailable = true
    }

    func adoptCatalogsTask(_ task: Task<[(order: Int, row: HomeRow)], Never>, generation: Int) {
        guard generation == loadGeneration else {
            task.cancel()
            return
        }
        catalogsTask = task
    }

    /// Invalide les écritures de la génération précédente.
    @discardableResult
    func advanceLoadGeneration() -> Int {
        catalogsTask?.cancel()
        catalogsTask = nil
        loadGeneration += 1
        return loadGeneration
    }

    func clear() {
        advanceLoadGeneration()
        resume = []
        nextUp = []
        upcoming = []
        libraries = []
        catalogPlaceholders = []
        catalogRowsReport = []
        loading = true
        error = nil
        catalogsLoadedAt = nil
    }
}
