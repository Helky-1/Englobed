import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

extension MainViewContent {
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

        place = .home
        mountedPlaces.insert(.home)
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
                    choice = next
                    return
                }
            }
        }
        paths[.home] = NavigationPath([Route.item(item)])
    }

    func startOnPage() async {
        for wait in [300, 700, 1000] {
            try? await Task.sleep(for: .milliseconds(wait))
            if railFocus.wrappedValue != nil { resetFocus(in: shellScope) }
        }
        railLocked = false
    }

    /// Moves focus from the rail to the page just chosen, so the rail closes without a press right.
    /// Focus is re-picked within the whole screen, where the page is the preferred default; a scope
    /// holding only the page wouldn't take focus from the rail. The rail is off meanwhile, so it
    /// can't be picked again, and a second try covers a page still appearing.
    func scheduleFocusReset(after milliseconds: UInt64) {
        let expectedPlace = place
        focusResetTask?.cancel()
        focusResetTask = Task {
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled, place == expectedPlace, railFocus.wrappedValue != nil else { return }
            resetFocus(in: shellScope)
        }
    }

    func leaveRail() {
        railLocked = true
        leaveRailTask?.cancel()
        leaveRailTask = Task {
            for wait in [100, 350] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                guard railFocus.wrappedValue != nil else { break }
                resetFocus(in: shellScope)
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            railLocked = false
        }
    }

    /// Tabs across the top in place of the rail (Navigation: Top bar), as the web app's TV top bar:
    /// the places in a pill, with Settings and you at the end.
    var top: Bool { prefs.tvNavigation == "top" }

    var topTabs: some View {
        HStack(spacing: Theme.px(6)) {
            BrandLogo(height: Theme.px(22))
                .frame(height: Theme.px(22))
            // The places centred between the logo and Settings and you: every place named where they
            // fit, else only the one you're on, the rest by their icons.
            Spacer(minLength: Theme.px(12))
            ViewThatFits(in: .horizontal) {
                places(named: true)
                places(named: false)
            }
            .layoutPriority(1)
            Spacer(minLength: Theme.px(12))
            tab(.settings)
            tab(.account)
        }
        .padding(.horizontal, Theme.px(40))
        .padding(.top, Theme.px(16))
        // Largeur du conteneur parent (pas UIScreen) — évite de pousser les pages hors bords.
        .frame(maxWidth: .infinity, minHeight: Theme.topBarInset, maxHeight: Theme.topBarInset, alignment: .topLeading)
        .focusSection()
        // Down goes to the page, should the focus engine find nothing straight below a tab.
        .onMoveCommand { direction in
            guard direction == .down else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                if railFocus.wrappedValue != nil { leaveRail() }
            }
        }
        .disabled(railLocked)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    func places(named: Bool) -> some View {
        HStack(spacing: Theme.px(2)) {
            ForEach(Place.main) { tab($0, named: named || $0 == place) }
        }
        .padding(Theme.px(4))
        .background(Color(white: 17 / 255).opacity(0.85), in: Capsule())
        .fixedSize()
    }

    func tab(_ item: Place, named: Bool = true) -> some View {
        Button {
            selectPlace(item)
        } label: {
            TopTab(item: item, current: item == place, named: named, avatar: avatarURL)
        }
        .buttonStyle(RailButtonStyle())
        .focused(railFocus, equals: item)
    }

    var rail: some View {
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            BrandLogo(height: Theme.px(32))
                .frame(width: Theme.px(24), height: Theme.px(32))
                .padding(.horizontal, Theme.px(14))
                .padding(.bottom, Theme.px(24))
            entry(.account)
            Rectangle().fill(.white.opacity(0.1)).frame(height: Theme.px(1))
                .padding(.horizontal, Theme.px(12))
                .padding(.vertical, Theme.px(4))
            ForEach(Place.main) { entry($0) }
            Spacer(minLength: 0)
            entry(.settings)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(32))
        // The rail keeps its icons' width when it opens: its names are drawn beside the buttons,
        // not in them, so the page stays to their right and a press right reaches it.
        .frame(width: Theme.px(80), alignment: .leading)
        .frame(maxHeight: .infinity)
        .focusSection()
        .focusScope(railScope)
        // Off for a moment after a choice, which hands focus to the page; and in screenshot mode,
        // where the page takes focus as it does on a real Apple TV.
        .disabled(railLocked)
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

    func entry(_ item: Place) -> some View {
        // You and Settings open the same page; only the one chosen shows as current.
        let current = item == place
        return Button {
            selectPlace(item)
            leaveRail()
        } label: {
            RailEntry(item: item, current: current, open: open, avatar: avatarURL)
        }
        .buttonStyle(RailButtonStyle())
        .focused(railFocus, equals: item)
        .prefersDefaultFocus(current, in: railScope)
        .accessibilityLabel(Text(item.name))
    }

    var avatarURL: URL? { nil }
}
