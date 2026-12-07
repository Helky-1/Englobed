import StremioKit
import SwiftUI

extension Notification.Name {
    /// Watched or favourite state changed, so pages showing it load again.
    static let watchStateChanged = Notification.Name("englobed.watchStateChanged")
}

private struct PlayItemKey: EnvironmentKey {
    static let defaultValue: (Item, PlayMode) -> Void = { _, _ in }
}

private struct OpenRouteKey: EnvironmentKey {
    static let defaultValue: (Route) -> Void = { _ in }
}

private struct OpenRootRouteKey: EnvironmentKey {
    static let defaultValue: (Route) -> Void = { _ in }
}

extension EnvironmentValues {
    var playItem: (Item, PlayMode) -> Void {
        get { self[PlayItemKey.self] }
        set { self[PlayItemKey.self] = newValue }
    }

    var openRoute: (Route) -> Void {
        get { self[OpenRouteKey.self] }
        set { self[OpenRouteKey.self] = newValue }
    }

    /// Remplace la pile de navigation par une seule route (ex. retour fiche série).
    var openRootRoute: (Route) -> Void {
        get { self[OpenRootRouteKey.self] }
        set { self[OpenRootRouteKey.self] = newValue }
    }
}

struct ItemMenu: ViewModifier {
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Environment(\.playItem) private var play
    @Environment(\.openRoute) private var openRoute
    let item: Item
    var onPage = false

    private var played: Bool { item.userData?.played == true }

    private var playsStraight: Bool {
        prefs.autoPlayFirst || (item.resumeMs != nil && LastVersions.get(item.id) != nil)
    }
    private var favourite: Bool { item.userData?.isFavorite == true }

    func body(content: Content) -> some View {
        content.contextMenu {
            if item.playable {
                Button { play(item, .usual) } label: {
                    Label(item.resumeMs != nil ? L("Resume") : L("Play"), systemImage: "play.fill")
                }
                if playsStraight {
                    Button { play(item, .list) } label: {
                        Label(L("Choose a version"), systemImage: "list.bullet")
                    }
                } else {
                    Button { play(item, .straight) } label: {
                        Label(L("Play straight away"), systemImage: "forward.end")
                    }
                }
            }
            if item.isEpisode, let seriesId = item.seriesId {
                Button {
                    openRoute(.item(Item(id: seriesId, name: item.seriesName, type: "Series")))
                } label: {
                    Label(L("Go to show"), systemImage: "tv")
                }
            } else if !onPage {
                Button {
                    openRoute(.item(item))
                } label: {
                    Label(L("Open"), systemImage: "info.circle")
                }
            }
            if item.type != "BoxSet" {
                if !played || item.resumeMs != nil {
                    Button { Task { await markWatched() } } label: {
                        Label(L("Mark watched"), systemImage: "checkmark")
                    }
                }
                if item.isEpisode, played {
                    Button { Task { await markUnwatched() } } label: {
                        Label(L("Mark unwatched"), systemImage: "eye.slash")
                    }
                }
                if item.resumeMs != nil {
                    Button { Task { await removeContinue() } } label: {
                        Label(L("Remove from continue watching"), systemImage: "arrow.counterclockwise")
                    }
                }
            }
            if favourite || item.type == "Movie" || item.isSeries {
                Button {
                    Task { await toggleFavourite() }
                } label: {
                    Label(favourite ? L("Remove favourite") : L("Add favourite"), systemImage: favourite ? "heart.slash" : "heart")
                }
            }
        }
    }

    private func markWatched() async {
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        let ctx = (item.isEpisode || item.isSeries)
            ? await StremioLibraryBridge.episodeLibraryContext(for: item, session: session)
            : nil
        let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, item.stremioID],
            nameHint: item.seriesName ?? item.name
        )
        let row: StremioKit.LibraryItem
        if item.isEpisode, let ctx {
            row = StremioLibraryBridge.markingEpisode(
                item,
                watched: true,
                existing: existing,
                episodeIDs: ctx.episodeIDs,
                preferredLibraryID: ctx.preferredLibraryID
            )
        } else if item.isSeries, let ctx {
            row = StremioLibraryBridge.markingSeries(
                item,
                watched: true,
                existing: existing,
                episodeIDs: ctx.episodeIDs,
                preferredLibraryID: ctx.preferredLibraryID
            )
        } else {
            row = StremioLibraryBridge.item(
                from: item,
                positionSeconds: existing?.state.durationSeconds
                    ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
                durationSeconds: existing?.state.durationSeconds
                    ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
                existing: existing,
                preferredLibraryID: ctx?.preferredLibraryID
            )
        }
        await session.services.library.markWatched(row)
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    /// Épisode déjà vu → non vu (même chemin que `DetailView.setPlayed(false)`).
    private func markUnwatched() async {
        guard item.isEpisode else { return }
        let key = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
        let ctx = await StremioLibraryBridge.episodeLibraryContext(for: item, session: session)
        let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, item.stremioID],
            nameHint: item.seriesName ?? item.name
        )
        guard let ctx else { return }
        let row = StremioLibraryBridge.markingEpisode(
            item,
            watched: false,
            existing: existing,
            episodeIDs: ctx.episodeIDs,
            preferredLibraryID: ctx.preferredLibraryID
        )
        await session.services.library.recordProgress(item: row, debounce: false)
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    private func removeContinue() async {
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        let ctx = (item.isEpisode || item.isSeries)
            ? await StremioLibraryBridge.episodeLibraryContext(for: item, session: session)
            : nil
        if let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, item.stremioID],
            nameHint: item.seriesName ?? item.name
        ) {
            await session.services.library.removeFromContinueWatching(existing)
        }
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    private func toggleFavourite() async {
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        let ctx = (item.isEpisode || item.isSeries)
            ? await StremioLibraryBridge.episodeLibraryContext(for: item, session: session)
            : nil
        let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, item.stremioID],
            nameHint: item.seriesName ?? item.name
        )
        let row = StremioLibraryBridge.item(
            from: item,
            positionSeconds: existing?.state.positionSeconds ?? 0,
            durationSeconds: existing?.state.durationSeconds
                ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
            existing: existing,
            preferredLibraryID: ctx?.preferredLibraryID
        )
        await session.services.library.setInLibrary(row, included: !favourite)
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }
}

extension View {
    func itemMenu(_ item: Item, onPage: Bool = false) -> some View {
        modifier(ItemMenu(item: item, onPage: onPage))
    }

    func reloadOnWatchChange(_ action: @escaping () async -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .watchStateChanged)) { _ in
            Task { await action() }
        }
    }
}
