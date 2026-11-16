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
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @Environment(\.playItem) private var play
    @Environment(\.openRoute) private var openRoute
    @Environment(\.removeFromPlaylist) private var removeFromPlaylist
    let item: Item
    @State private var adding = false
    var onPage = false

    private var played: Bool { item.userData?.played == true }

    private var playsStraight: Bool {
        prefs.autoPlayFirst || (item.resumeMs != nil && LastVersions.get(item.id) != nil)
    }
    private var favourite: Bool { item.userData?.isFavorite == true }
    private var stremioMode: Bool { session.authKey != nil }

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
                    openRoute(item.isFolder ? .library(item) : .item(item))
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
                if item.resumeMs != nil {
                    Button { Task { await removeContinue() } } label: {
                        Label(L("Remove from continue watching"), systemImage: "arrow.counterclockwise")
                    }
                }
            }
            if favourite || item.type == "Movie" || item.isSeries {
                Button {
                    if stremioMode {
                        Task { await toggleFavourite() }
                    } else {
                        jellyAct { client, userId in
                            try await client.call(favourite ? "DELETE" : "POST", "/UserFavoriteItems/\(item.id)", ["userId": userId])
                        }
                    }
                } label: {
                    Label(favourite ? L("Remove favourite") : L("Add favourite"), systemImage: favourite ? "heart.slash" : "heart")
                }
            }
            if !stremioMode, item.playable || item.isSeries {
                Button { adding = true } label: { Label(L("Add to playlist"), systemImage: "text.badge.plus") }
            }
            if let removeFromPlaylist {
                Button(role: .destructive) { removeFromPlaylist(item) } label: {
                    Label(L("Remove from playlist"), systemImage: "minus.circle")
                }
            }
        }
        .fullScreenCover(isPresented: $adding) {
            AddToPlaylist(item: item) { adding = false }
                .environmentObject(session)
                .presentationBackground(.clear)
        }
    }

    private func markWatched() async {
        if stremioMode {
            let key = item.isEpisode
                ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
                : item.stremioID
            let existing = session.services.library.item(id: key)
            let row: StremioKit.LibraryItem
            if item.isEpisode,
               let ids = await StremioLibraryBridge.episodeIDs(for: item, session: session) {
                row = StremioLibraryBridge.markingEpisode(
                    item, watched: true, existing: existing, episodeIDs: ids
                )
            } else {
                row = StremioLibraryBridge.item(
                    from: item,
                    positionSeconds: existing?.state.durationSeconds
                        ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
                    durationSeconds: existing?.state.durationSeconds
                        ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
                    existing: existing
                )
            }
            await session.services.library.markWatched(row)
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
            return
        }
        jellyAct { client, userId in
            try await client.call("POST", "/UserPlayedItems/\(item.id)", ["userId": userId])
        }
    }

    private func removeContinue() async {
        if stremioMode {
            let key = item.isEpisode
                ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
                : item.stremioID
            if let existing = session.services.library.item(id: key) {
                await session.services.library.removeFromContinueWatching(existing)
            }
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
            return
        }
        jellyAct { client, userId in
            let _: UserData? = try await client.post(
                "/UserItems/\(item.id)/UserData",
                ["userId": userId],
                body: ["PlaybackPositionTicks": 0]
            )
        }
    }

    private func toggleFavourite() async {
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        let existing = session.services.library.item(id: key)
        let row = StremioLibraryBridge.item(
            from: item,
            positionSeconds: existing?.state.positionSeconds ?? 0,
            durationSeconds: existing?.state.durationSeconds
                ?? max(1, Double(item.runTimeTicks ?? 0) / 10_000_000),
            existing: existing
        )
        await session.services.library.setInLibrary(row, included: !favourite)
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    private func jellyAct(_ change: @escaping (JellyfinClient, String) async throws -> Void) {
        guard let client = session.client, let userId = session.userId else { return }
        Task {
            do {
                try await change(client, userId)
            } catch {
                AppLog.warn("menu", "\(error.localizedDescription)")
            }
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        }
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
