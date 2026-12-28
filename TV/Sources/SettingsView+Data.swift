import StremioKit
import SwiftUI

extension SettingsView {
    @ViewBuilder var dataSettings: some View {
        youtubeLocalBackupSettings
        section(L("Cache application"), note: L("Images, catalogues, métadonnées TMDB, IntroDB et EPG. Ne touche pas au compte ni à la bibliothèque.")) {
            row(
                L("Vider le cache"),
                value: clearCachesBusy ? L("…") : clearCachesStatus,
                help: SettingsHelpModel.copy("app.cache")
            ) {
                guard !clearCachesBusy else { return }
                // Purge directe : pas d’alert (un 2ᵉ `.alert` sur SettingsView était silencieux sur tvOS).
                Task { await clearAllAppCaches() }
            }
            note(L("Utile après un bug d’affiche / posters saisons, ou pour forcer un rechargement réseau."))
        }
        section(L("Bibliothèque Stremio"), note: L("Cache local de progression et marques « vu » sur cette Apple TV. Le compte cloud n’est pas effacé.")) {
            row(
                L("Effacer puis réimporter"),
                value: libraryReimportBusy ? L("…") : libraryReimportStatus
            ) {
                guard !libraryReimportBusy else { return }
                confirmLibraryReset = true
            }
            note(L("Supprime library.json local, vide Continuer / Suivant, puis pull forcé depuis Stremio."))
            row(L("Voir les logs"), value: librarySessionLogs.isEmpty ? "" : L("%ld lignes", librarySessionLogs.count)) {
                presentation = .libraryLogs
            }
            note(L("Journal détaillé : inventaire, chaque série/épisode VU aligné, erreurs meta/bitfield/ancre."))
        }
        section(L("Accueil Stremio"), note: L("État du dernier chargement des catalogues / rangées de la home.")) {
            let report = home.catalogRowsReport
            let loaded = report.filter { $0.status == .loaded }.count
            let empty = report.filter { $0.status == .empty }.count
            let failed = report.filter { $0.status == .failed }.count
            let summary = report.isEmpty
                ? ""
                : L("%ld ok · %ld vides · %ld échecs", loaded, empty, failed)
            row(L("Rangées de la home"), value: summary) {
                presentation = .homeRowsReport
            }
            note(L("Pour chaque catalogue : chargé, vide ou échec, avec la raison (HTTP, timeout, JSON…)."))
        }
    }

    /// Purge caches perf (images, catalogues, TMDB, IntroDB, IPTV) — pas library / auth / prefs.
    @MainActor
    func clearAllAppCaches() async {
        guard !clearCachesBusy else { return }
        clearCachesBusy = true
        clearCachesStatus = L("…")
        defer { clearCachesBusy = false }

        ImageMemoryCache.clear()
        services.metas.clearCache()
        await IntroDB.clearCache()
        URLCache.shared.removeAllCachedResponses()

        // Disque : tout `Caches/EnglobeD/*` sauf la bibliothèque locale.
        if let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("EnglobeD", isDirectory: true)
        {
            let keep = Set(["library"])
            if let children = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                for url in children where !keep.contains(url.lastPathComponent) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }

        // Recréer dossiers + mémoires après wipe disque, puis IPTV (reload).
        services.tmdb.clearCache()
        services.catalogs.clearCache()
        IPTVStore.shared.clearCaches()

        // Accueil : forcer un rechargement catalogues (snapshot vidé).
        home.catalogsLoadedAt = nil
        home.libraries = []
        home.catalogRowsReport = []
        home.loading = true

        clearCachesStatus = L("OK")
        AppLog.info("cache", "purge complète (hors bibliothèque)")
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    /// Vide le cache bibliothèque local puis re-pull Stremio, avec logs tag `Library`.
    @MainActor
    func reimportStremioLibrary() async {
        guard !libraryReimportBusy else { return }
        libraryReimportBusy = true
        libraryReimportStatus = L("…")
        librarySessionLogs = []
        defer { libraryReimportBusy = false }

        func log(_ message: String, warn: Bool = false) {
            if warn {
                AppLog.warn("Library", message)
            } else {
                AppLog.info("Library", message)
            }
            let stamp = ISO8601DateFormatter().string(from: Date())
            librarySessionLogs.append("\(stamp) \(warn ? "W" : "I") Library: \(AppLog.redact(message))")
        }

        let beforeBoard = session.services.library.libraryBoard().count
        let beforeCV = session.services.library.continueWatching().count
        log("réimport demandé — \(beforeBoard) entrées locales, \(beforeCV) continuer")

        session.services.library.clear()
        home.resume = []
        home.nextUp = []
        TopShelfStore.save(.init(sections: []))
        log("cache local effacé (library.json + Continuer / Suivant + Top Shelf)")

        do {
            _ = try await session.services.library.pull(force: true)
            let boardItems = session.services.library.libraryBoard()
            let board = boardItems.count
            let cv = session.services.library.continueWatching().count
            log("pull OK — \(board) entrées, \(cv) continuer")
            libraryReimportStatus = L("Diagnostic…")
            await StremioLibraryBridge.logWatchedImportDiagnostics(
                items: boardItems,
                session: session
            ) { message, warn in
                log(message, warn: warn)
            }
            libraryReimportStatus = L("%ld titres", board)
            presentation = .libraryLogs
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        } catch {
            log(error.localizedDescription, warn: true)
            libraryReimportStatus = L("Échec")
            presentation = .libraryLogs
        }
    }
}

/// Feuille des logs de réimport bibliothèque (session courante ou filtre AppLog).
struct LibraryReimportLogPanel: View {
    let text: String
    let done: () -> Void

    var body: some View {
        SettingsPanel(done: done, usesGlass: false, maxWidth: 1200) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                HStack {
                    Text(L("Logs bibliothèque"))
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: 0)
                    Button(L("Fermer"), action: done)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                }
                DiagnosticLogScroll(
                    text: text.isEmpty ? L("Aucun log Library pour le moment.") : text
                )
            }
            .frame(maxWidth: 1120, maxHeight: 760)
        }
    }
}

/// Rapport diagnostic des catalogues Accueil (dernier load).
struct HomeRowsReportPanel: View {
    let text: String
    let done: () -> Void

    var body: some View {
        SettingsPanel(done: done, usesGlass: false, maxWidth: 1200) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                HStack {
                    Text(L("Rangées de la home"))
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: 0)
                    Button(L("Fermer"), action: done)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                }
                DiagnosticLogScroll(
                    text: text.isEmpty
                        ? L("Aucun rapport pour le moment. Ouvrez l’Accueil pour charger les catalogues.")
                        : text
                )
            }
            .frame(maxWidth: 1120, maxHeight: 760)
        }
    }
}
