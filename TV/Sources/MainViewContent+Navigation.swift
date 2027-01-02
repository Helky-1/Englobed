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
        case .account: YouView()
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

        // Lien Top Shelf d'un épisode (`type: episode`) : la série d'abord, l'épisode exact ensuite.
        if target.type == "episode", let episodeTarget = EpisodeDeepLink.target(
            episodeID: target.id,
            seriesID: target.seriesID
        ) {
            await openEpisodeLink(episodeTarget, shouldPlay: target.shouldPlay)
            return
        }

        let id = target.id
        let candidateTypes = target.type.map { [$0] } ?? ["movie", "series"]
        if session.authKey != nil, session.services.installed.isEmpty {
            await session.refreshAddons()
            if Task.isCancelled { return }
        }
        let addons = session.services.installed
        var resolvedItem: Item?
        for candidateType in candidateTypes {
            let candidate = deepLinkItem(id: id, type: candidateType, inferEpisode: target.type == nil)
            if session.authKey != nil, !addons.isEmpty {
                let meta = try? await session.services.metas.meta(
                    type: candidate.stremioType,
                    id: candidate.stremioID,
                    addons: addons
                )
                if Task.isCancelled { return }
                if let meta { resolvedItem = meta.asItem() }
            } else {
                resolvedItem = candidate
            }
            if resolvedItem != nil { break }
        }
        guard let item = resolvedItem else {
            deepLinkNotice = L("This title couldn't be found.")
            return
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

    /// Lien épisode : charge la série, retrouve l'épisode dont l'id est l'id reçu.
    /// « play » lit CET épisode à sa position de reprise ; sinon (ou épisode introuvable) ouvre la série.
    func openEpisodeLink(_ target: EpisodeDeepLink.Target, shouldPlay: Bool) async {
        if session.authKey != nil, session.services.installed.isEmpty {
            await session.refreshAddons()
            if Task.isCancelled { return }
        }
        let addons = session.services.installed
        // Type de meta accepté par l'addon : « series », ou « anime » pour les
        // addons Kitsu/anime qui déclarent ce type dans leur manifeste.
        var meta: StremioMeta?
        for candidateType in ["series", "anime"] {
            if let found = try? await session.services.metas.meta(
                type: candidateType, id: target.seriesID, addons: addons
            ) {
                meta = found
                break
            }
            if Task.isCancelled { return }
        }
        guard let meta else {
            deepLinkNotice = L("This title couldn't be found.")
            return
        }
        if Task.isCancelled { return }
        let library = session.services.library.item(
            matching: meta.libraryLookupIDs + [target.seriesID, meta.id],
            nameHint: meta.name
        )
        let episodes = StremioLibraryBridge.stampedEpisodes(from: meta, library: library)
        let index = EpisodeDeepLink.episodeIndex(in: episodes, receivedID: target.episodeID) { item in
            [item.id, item.stremioID]
        }
        if EpisodeDeepLink.action(shouldPlay: shouldPlay, episodeFound: index != nil) == .playEpisode,
           let index {
            let now = Date().timeIntervalSince1970
            let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
            if gate.accepted {
                lastPlayOpenAt = gate.nextStamp
                if let next = await playChoice(for: episodes[index], session: session) {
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
        paths[.home] = NavigationPath([Route.item(meta.asItem())])
    }

    func deepLinkItem(id: String, type: String, inferEpisode: Bool) -> Item {
        let itemType: String
        switch type {
        case "episode": itemType = "Episode"
        case "series": itemType = "Series"
        default: itemType = "Movie"
        }
        var item = Item(id: id, name: nil, type: itemType)
        item.aiostreams = ItemExtension(sharedId: id)
        item.locationType = "File"
        let isEpisode = type == "episode" || (
            inferEpisode && type == "series" && StremioMeta.seriesID(fromEpisodeID: id) != id
        )
        if isEpisode {
            item.type = "Episode"
            item.seriesId = StremioMeta.seriesID(fromEpisodeID: id)
        }
        return item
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
