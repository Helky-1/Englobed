import EnglobeDCore
import StremioKit
import SwiftUI

struct CatalogBrowseView: View {
    @Environment(Session.self) private var session
    @Environment(\.cardChrome) private var chrome
    let catalog: StremioCatalogRef
    @State private var items: [Item] = []
    @State private var loading = false
    @State private var started = false
    @State private var exhausted = false
    /// Échec de chargement (réseau/HTTP/décodage) — distinct d'une bibliothèque réellement vide.
    @State private var loadError: String?
    /// Prochain `skip` brut : nombre de metas réellement reçues, pas le nombre d'items uniques affichés.
    @State private var rawOffset = 0
    /// Invalide toute opération en vol, notamment après `onDisappear` (tâches non structurées).
    @State private var loadGeneration = 0
    @State private var pageTask: Task<Void, Never>?
    @Bindable private var reachability = NetworkReachability.shared

    private var shape: MediaCard.Shape {
        catalog.usesWidePosters ? .video169 : .poster23
    }

    private var width: CGFloat {
        catalog.usesWidePosters ? EnglobedDesign.gridWidth4 : PosterLink.width(chrome.posterSize)
    }

    var body: some View {
        ScrollView {
            RefontePageTitle(text: catalog.title)
            if items.isEmpty && (!started || loading) {
                RefonteSkeletonGrid(shape: shape, width: width)
            } else {
                PosterGrid(items: items, wide: catalog.usesWidePosters) {
                    startNextPage()
                }
            }
            if loading && !items.isEmpty {
                RefonteSkeletonGrid(count: 4, shape: shape, width: width)
            }
            if !loading && started && items.isEmpty {
                if let loadError {
                    EnglobedMessageStateView(
                        kind: .error,
                        message: loadError,
                        actionTitle: L("Try again"),
                        onAction: { retry() }
                    )
                } else {
                    EnglobedMessageStateView(
                        kind: .empty,
                        message: L("Nothing in this library."),
                        actionTitle: L("Try again"),
                        onAction: { retry() }
                    )
                }
            }
        }
        .edgeToEdge()
        .task(id: catalog.id) {
            guard !started else { return }
            started = true
            await more()
        }
        .onDisappear {
            pageTask?.cancel()
            pageTask = nil
            // Invalide toute opération en vol : aucune réponse ne peut publier après la disparition.
            loadGeneration += 1
            loading = false
        }
    }

    /// Démarre une pagination sans annuler une opération déjà en vol (le garde `loading` de `more()` sérialise).
    private func startNextPage() {
        guard !loading else { return }
        pageTask?.cancel()
        pageTask = Task { await more() }
    }

    /// Relance depuis le début après un état vide (première page vide ou en échec).
    private func retry() {
        pageTask?.cancel()
        pageTask = Task {
            exhausted = false
            rawOffset = 0
            loadError = nil
            await more()
        }
    }

    private func more() async {
        guard !loading, !exhausted else { return }
        loadGeneration += 1
        let generation = loadGeneration
        let skip = rawOffset
        loading = true
        defer { if generation == loadGeneration { loading = false } }
        let outcome = await session.services.catalogs.catalogPage(
            addonID: catalog.addonID,
            addonName: catalog.addonName,
            baseURL: catalog.baseURL,
            type: catalog.catalogType,
            catalogID: catalog.catalogID,
            skip: skip
        )
        guard !Task.isCancelled, generation == loadGeneration else { return }
        switch outcome {
        case .failure(let failure):
            // Une annulation n'est pas une erreur affichable ; un échec ne vaut jamais fin de pagination.
            guard !failure.isCancellation else { return }
            // Les items déjà affichés sont conservés ; l'offset n'avance pas (prochaine sollicitation retente).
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
            // Déduplication par id stable dans la page et contre l'existant (première occurrence conservée).
            var seen = Set(items.map(\.id))
            var added = 0
            for item in mapped where seen.insert(item.id).inserted {
                items.append(item)
                added += 1
            }
            // L'offset avance du brut reçu ; une page annulée ou obsolète ne l'avance pas.
            rawOffset += page.count
            // Pas de taille de page supposée : fin sur page vide, et garde-fou anti-boucle
            // si une page n'apporte aucun nouvel item (addon qui ignore `skip`, doublons complets).
            if added == 0 { exhausted = true }
        }
    }
}
