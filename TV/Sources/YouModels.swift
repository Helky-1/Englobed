import EnglobeDCore
import StremioKit
import SwiftUI

/// Groupe Activity par jour — id stable (le jour), éléments aux ids stables.
struct ActivityDayGroup: Identifiable {
    let id: String
    let day: Date?
    let items: [Item]
}

struct HistoryEntry: Decodable {
    var kind: String?
    var played: Bool?
    var positionMs: Double?
    var durationMs: Double?
    var lastPlayedAt: Double?
    var sortAt: Double?
    var item: Item
}

/// Données de l'onglet Favoris, détenues par `YouView` : changer de section
/// ne recharge pas à vide, et un rechargement garde la liste affichée.
@Observable
@MainActor
final class YouFavoritesModel {
    private(set) var items: [Item] = []
    private(set) var loaded = false
    private(set) var loadFailed = false
    var sort: SortKey = .added
    var descending = true
    /// Un chargement ancien qui finit après un plus récent n'écrase rien.
    @ObservationIgnored private var loadGeneration = 0

    var sortIdentity: String { "\(sort.rawValue)|\(descending)" }

    /// Recharge sans vider la liste ; en cas d'échec sans rien de neuf, garde l'ancienne liste.
    func load(session: Session) async {
        loadGeneration += 1
        let generation = loadGeneration
        var failed = false
        do {
            _ = try await session.services.library.pull(force: false)
        } catch {
            failed = true
        }
        guard !Task.isCancelled, generation == loadGeneration else { return }
        var listed = await StremioLibraryBridge.enrichBoard(
            session.services.library.libraryBoard(),
            session: session
        )
        switch sort {
        case .name:
            listed.sort {
                ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == (descending ? .orderedDescending : .orderedAscending)
            }
        case .added, .released, .rating, .runtime:
            if !descending { listed.reverse() }
        }
        guard !Task.isCancelled, generation == loadGeneration else { return }
        if failed && listed.isEmpty {
            loadFailed = items.isEmpty
            loaded = true
            return
        }
        items = listed
        loadFailed = false
        loaded = true
    }
}

/// Données de l'onglet Activité, détenues par `YouView` (mêmes garanties que Favoris).
@Observable
@MainActor
final class YouActivityModel {
    private(set) var days: [ActivityDayGroup] = []
    private(set) var loaded = false
    private(set) var loadFailed = false
    /// Un chargement ancien qui finit après un plus récent n'écrase rien.
    @ObservationIgnored private var loadGeneration = 0

    /// Recharge toute la liste (pas de pagination) sans la vider ; en cas d'échec
    /// sans rien de neuf, garde les groupes affichés.
    func load(session: Session) async {
        loadGeneration += 1
        let generation = loadGeneration
        var failed = false
        do {
            _ = try await session.services.library.pull(force: false)
        } catch {
            failed = true
        }
        let rows = session.services.library.libraryBoard()
            .filter {
                $0.state.lastWatched != nil || $0.state.timeOffset > 0 || $0.state.isWatched
            }
            .sorted {
                ($0.state.lastWatched?.date ?? $0._mtime.date)
                    > ($1.state.lastWatched?.date ?? $1._mtime.date)
            }
        let listed = await StremioLibraryBridge.enrichBoard(rows, session: session)
        guard !Task.isCancelled, generation == loadGeneration else { return }
        let byId = Dictionary(rows.map { ($0._id, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = listed.compactMap { item -> HistoryEntry? in
            guard let lib = byId[item.id] else { return nil }
            let when = lib.state.lastWatched?.date ?? lib._mtime.date
            let ms = when.timeIntervalSince1970 * 1000
            return HistoryEntry(
                kind: "play",
                played: lib.state.isWatched,
                positionMs: Double(lib.state.timeOffset),
                durationMs: Double(lib.state.duration),
                lastPlayedAt: ms,
                sortAt: ms,
                item: item
            )
        }
        let groups = ActivityDayGrouping.grouped(
            entries,
            day: { entry in
                (entry.lastPlayedAt ?? entry.sortAt).map { Date(timeIntervalSince1970: $0 / 1000) }
            },
            key: { entry in
                entry.item.isEpisode ? (entry.item.seriesId ?? entry.item.id) : entry.item.id
            },
            calendar: .current
        ).map { group in
            ActivityDayGroup(
                id: group.day.map { String(Int($0.timeIntervalSince1970)) } ?? "earlier",
                day: group.day,
                items: group.elements.map(\.item)
            )
        }
        if failed && groups.isEmpty {
            loadFailed = days.isEmpty
            loaded = true
            return
        }
        days = groups
        loadFailed = false
        loaded = true
    }
}
