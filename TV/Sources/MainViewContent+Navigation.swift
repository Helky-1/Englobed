import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

extension MainViewContent {
    func disarmExit() {
        exitHint?.cancel()
        exitHint = nil
        exitArmed = false
    }

    func persistShellState() {
        ShellStateRestore.save(
            ShellStateSnapshot(
                place: place.rawValue,
                iptvCategory: Preferences.string(.liveGroup),
                lastChannelId: Preferences.string(.liveLastChannel),
                railFocusByRow: Preferences.stringDictionary(.shellRailFocus)
            ),
            setString: { value, key in
                if let pref = PrefKey(rawValue: key) { Preferences.set(value, for: pref); return }
                UserDefaults.standard.set(value, forKey: key)
            },
            setDictionary: { value, key in
                if let pref = PrefKey(rawValue: key) { Preferences.set(value, for: pref); return }
                UserDefaults.standard.set(value, forKey: key)
            }
        )
    }

    func selectPlace(_ item: Place) {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlaceChangeAt, now: now)
        guard gate.accepted else { return }
        lastPlaceChangeAt = gate.nextStamp
        disarmExit()
        if item == place {
            paths[item] = NavigationPath()
        }
        place = item
        persistShellState()
    }

    func openMusic(_ playback: MusicQueuePlayback) {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
        guard gate.accepted else { return }
        lastPlayOpenAt = gate.nextStamp
        var version = VersionChoice(
            item: playback.current,
            startMs: nil,
            mode: .straight,
            queue: playback.upNext
        )
        version.youTubeQueueHistory = playback.history
        version.recordYouTubeHistory = true
        version.musicOriginalQueueIDs = playback.originalQueueIDs
        version.radio = playback.radio
        choice = version
    }

    func openQueueFromMusic() {
        place = .music
        mountedPlaces.insert(.music)
        paths[.music] = NavigationPath([Route.musicQueue])
        persistShellState()
    }

    func path(_ place: Place) -> Binding<NavigationPath> {
        Binding(get: { paths[place] ?? NavigationPath() }, set: { paths[place] = $0 })
    }

    @ViewBuilder func page(_ place: Place) -> some View {
        switch place {
        case .home: HomeView()
        case .discover: DiscoverView()
        case .twitch: TwitchLiveView()
        case .youtube: YouTubeLinkView()
        case .music: MusicView()
        case .live: LiveTVView()
        case .search: SearchView()
        case .account: SettingsView(start: .account)
        case .settings: SettingsView()
        }
    }

    func openYouTube(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata? = nil) {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
        guard gate.accepted else { return }
        lastPlayOpenAt = gate.nextStamp
        var version = VersionChoice(
            item: YouTubeItemBridge.item(
                for: id,
                name: metadata?.title,
                overview: metadata?.authorName,
                thumbnailURL: metadata?.thumbnailURL
            ),
            startMs: nil,
            mode: .straight
        )
        version.rememberYouTubeRecent = true
        version.recordYouTubeHistory = true
        choice = version
    }

    /// Opens or plays the title a link names (Top Shelf), from Home — froid ou déjà ouverte.
    func followLink() async {
        guard let pending = DeepLink.takePending() else { return }
        switch DeepLinkParse.parse(pending) {
        case .invalid:
            deepLinkNotice = L("This link isn't valid.")
            return
        case .missingContent:
            deepLinkNotice = L("This title couldn't be found.")
            return
        case .ok(let target):
            await openDeepLink(target)
        }
    }

    func openDeepLink(_ target: DeepLinkTarget) async {
        if case .youtube(let value) = target {
            guard let id = YouTubeURLParser.videoID(from: value) else {
                deepLinkNotice = L("This link isn't a valid YouTube video link.")
                return
            }
            openYouTube(id)
            return
        }

        let id = target.id
        // Stremio : l’id Top Shelf est l’id meta / épisode.
        var item = Item(id: id, name: nil, type: id.contains(":") ? "Episode" : "Movie")
        item.aiostreams = ItemExtension(sharedId: id)
        item.locationType = "File"
        if id.split(separator: ":").count >= 3 {
            item.type = "Episode"
            item.seriesId = StremioMeta.seriesID(fromEpisodeID: id)
        } else if session.services.installed.contains(where: {
            ($0.manifest.types ?? []).contains(where: { $0.caseInsensitiveCompare("series") == .orderedSame })
        }) {
            item.type = "Series"
        }

        // Vérifie l’existence meta quand possible — message si introuvable.
        if session.authKey != nil {
            if session.services.installed.isEmpty {
                await session.refreshAddons()
                if Task.isCancelled { return }
            }
            let addons = session.services.installed
            if !addons.isEmpty {
                let meta = try? await session.services.metas.meta(
                    type: item.stremioType,
                    id: item.stremioID,
                    addons: addons
                )
                if Task.isCancelled { return }
                guard let meta else {
                    deepLinkNotice = L("This title couldn't be found.")
                    return
                }
                item = meta.asItem()
            }
        }

        if target.shouldPlay {
            let now = Date().timeIntervalSince1970
            let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
            if gate.accepted {
                lastPlayOpenAt = gate.nextStamp
                if let next = await playChoice(for: item, session: session) {
                    if Task.isCancelled { return }
                    place = .home
                    mountedPlaces.insert(.home)
                    choice = next
                    return
                }
            }
        }
        if Task.isCancelled { return }
        place = .home
        mountedPlaces.insert(.home)
        paths[.home] = NavigationPath([Route.item(item)])
    }

    /// What Back does on a place's first page — voir `ShellMenuBehavior` / commentaire d’en-tête.
    var exitAction: (() -> Void)? {
        if deepLinkNotice != nil {
            return { deepLinkNotice = nil }
        }
        guard paths[place]?.isEmpty ?? true else { return nil }
        let context: ShellMenuContext = .rootTab(isHome: place == .home)
        switch ShellMenuBehavior.action(
            context,
            preventAccidentalExit: prefs.preventAccidentalExit,
            exitArmed: exitArmed
        ) {
        case .goHome:
            return { selectPlace(.home) }
        case .armExit:
            return {
                exitArmed = true
                exitHint?.cancel()
                exitHint = Task {
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { exitArmed = false }
                }
            }
        case .allowExit:
            return nil
        default:
            return nil
        }
    }
}
