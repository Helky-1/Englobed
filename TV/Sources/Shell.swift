import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

// MARK: - Bouton Menu (Back) — table de comportements
//
// Priorité du plus local au plus global (`ShellMenuBehavior` / EnglobeDCore) :
// 1. Feuille / menu / panneau → fermer l’overlay (`dismissibleOverlay`)
// 2. Player, overlays visibles → masquer chrome / panneaux (`playerOverlayVisible`)
// 3. Player, overlays masqués → fermer le player (`playerRoot`)
// 4. Fiche / sous-page (NavigationPath non vide) → pop (`nestedNavigation`) — géré par le système
// 5. Onglet racine ≠ Accueil → Accueil (`rootTab(isHome: false)`)
// 6. Accueil → quitter ; si « Prevent accidental exit », 2ᵉ Back dans ~2 s (`armExit` → `allowExit`)
//
// Les écrans (Settings pairing, panels player, etc.) posent leur propre `onExitCommand`
// pour le cas (1). `MainView.exitAction` couvre (5)–(6) quand la pile est vide.

/// The places the rail leads to (EnglobeD : Home, Discover, Twitch, YouTube, Music, Search, Live TV, Settings).
enum Place: String, CaseIterable, Identifiable {
    case account, home, discover, twitch, youtube, music, live, search, settings

    var id: String { rawValue }

    static let main: [Place] = [.home, .discover, .twitch, .youtube, .music, .search, .live]

    /// Pages de démarrage proposées dans les réglages.
    static let startPages: [Place] = [.home, .discover, .twitch, .youtube, .music, .search, .live]

    var name: String {
        switch self {
        case .account: return L("You")
        case .home: return L("Home")
        case .discover: return L("Discover")
        case .twitch: return L("Twitch")
        case .youtube: return L("YouTube")
        case .music: return L("Music")
        case .live: return L("Live TV")
        case .search: return L("Search")
        case .settings: return L("Settings")
        }
    }

    var icon: String {
        switch self {
        case .account: return "person.crop.circle"
        case .home: return "house"
        case .discover: return "square.grid.2x2"
        case .twitch: return "dot.radiowaves.left.and.right"
        case .youtube: return "play.rectangle"
        case .music: return "music.note"
        case .live: return "play.tv"
        case .search: return "magnifyingglass"
        case .settings: return "gearshape"
        }
    }
}

/// The web app's TV layout with its default navigation, the docked rail: icons down the
/// side that open out with names, over a shade, while the rail has focus.
struct MainView: View {
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    /// Opens on the restored / start page (jamais de secrets — ids d’onglet seulement).
    @State private var place: Place = MainView.initialPlace()
    /// Places already opened once: kept alive so returning does not remount (no full Home reload).
    @State private var mountedPlaces: Set<Place> = [MainView.initialPlace()]
    @State private var paths: [Place: NavigationPath] = [:]
    @FocusState private var railFocus: Place?
    /// What a card's menu asked to play, from any page.
    @State private var choice: VersionChoice?
    @Environment(MusicPlaybackSession.self) private var musicPlayback
    @FocusState private var miniPlayerFocused: Bool
    @Namespace private var railScope
    /// The whole screen, rail and page, which focus is re-picked within after a rail choice.
    @Namespace private var shellScope
    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Briefly true after a rail choice, so focus leaves the rail for the page; and at launch,
    /// so the app opens with the rail shut and focus on Home.
    @State private var railLocked = true
    /// A first Back on Home, which a second within a couple of seconds follows to leave.
    @State private var exitArmed = false
    @State private var exitHint: Task<Void, Never>?
    @State private var focusResetTask: Task<Void, Never>?
    @State private var leaveRailTask: Task<Void, Never>?
    /// Anti double-appui changement d’onglet / ouverture player.
    @State private var lastPlaceChangeAt: TimeInterval?
    @State private var lastPlayOpenAt: TimeInterval?
    @State private var deepLinkNotice: String?

    private var open: Bool { railFocus != nil }

    private static func initialPlace() -> Place {
        let snap = ShellStateRestore.load(
            string: { key in
                if let pref = PrefKey(rawValue: key) { return Preferences.string(pref) }
                return UserDefaults.standard.string(forKey: key)
            },
            stringArray: { key in
                if let pref = PrefKey(rawValue: key) { return Preferences.stringArray(pref) }
                return UserDefaults.standard.stringArray(forKey: key)
            },
            dictionary: { key in
                if let pref = PrefKey(rawValue: key) { return Preferences.stringDictionary(pref) }
                return UserDefaults.standard.dictionary(forKey: key) as? [String: String]
            }
        )
        return Place(rawValue: snap.place) ?? .home
    }

    private func persistShellState() {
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

    private func selectPlace(_ item: Place) {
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

    private func openMusic(_ playback: MusicQueuePlayback) {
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
        choice = version
    }

    private func openQueueFromMusic() {
        place = .music
        mountedPlaces.insert(.music)
        paths[.music] = NavigationPath([Route.musicQueue])
        persistShellState()
    }

    /// Where the shade stops being solid: past the open rail's widest name.
    private static let solidShade = Theme.px(12 + 232 + 32)

    private func path(_ place: Place) -> Binding<NavigationPath> {
        Binding(get: { paths[place] ?? NavigationPath() }, set: { paths[place] = $0 })
    }

    var body: some View {
        ZStack(alignment: .leading) {
            // The page colour, or the art of the title you're on (Background from artwork).
            WashBackground()

            // One stack per visited place (opacity hide), instead of `.id(place)` which destroyed
            // Home and forced a blank spinner + full network reload on every rail return.
            ZStack {
                ForEach(Place.allCases) { item in
                    // Include `place` so the first visit mounts in the same frame (not after onChange).
                    if mountedPlaces.contains(item) || item == place {
                        NavigationStack(path: path(item)) {
                            page(item)
                                .routes()
                                .toolbar(.hidden, for: .navigationBar)
                        }
                        // Pages déjà visitées restent montées (pas de reload Home) mais
                        // `isShellPlaceActive` gèle tasks / timers des onglets cachés.
                        .environment(\.isShellPlaceActive, place == item)
                        .opacity(place == item ? 1 : 0)
                        .allowsHitTesting(place == item)
                        .accessibilityHidden(place != item)
                        .zIndex(place == item ? 1 : 0)
                    }
                }
            }
            // Fondu croisé entre onglets (pages déjà montées) — pas de slide / scale.
            .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: place)
            // One area the focus can move into from the rail, wherever on the page it lands.
            .focusSection()
            // The page is where focus goes when the shell picks it again, rather than the rail.
            .prefersDefaultFocus(true, in: shellScope)
            .environment(\.openPlace, { place = $0 })
            .environment(\.openRoute, { route in
                var path = paths[place] ?? NavigationPath()
                path.append(route)
                paths[place] = path
            })
            .environment(\.openRootRoute, { route in
                paths[place] = NavigationPath([route])
            })
            .environment(\.playItem, { item, mode in
                let now = Date().timeIntervalSince1970
                let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
                guard gate.accepted else { return }
                lastPlayOpenAt = gate.nextStamp
                Task {
                    if let next = await playChoice(for: item, session: session, mode: mode) {
                        choice = next
                    } else if item.isSeries {
                        var path = paths[place] ?? NavigationPath()
                        path.append(Route.item(item))
                        paths[place] = path
                    }
                }
            })
            .environment(\.playMusic, { item, queue in
                openMusic(MusicQueuePlayback(current: item, upNext: queue, history: []))
            })
            .environment(\.playMusicQueue, { playback in
                openMusic(playback)
            })
            .padding(.leading, Theme.railInset)
            .padding(.top, Theme.topBarInset)
            .mask { pageEdge }
            .onChange(of: place) { _, new in
                mountedPlaces.insert(new)
                persistShellState()
                if new == .twitch {
                    NotificationCenter.default.post(name: .twitchBrowseBecameVisible, object: nil)
                }
                // Reposer le focus page après changement d’onglet (évite écran sans focus).
                scheduleFocusReset(after: 80)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background || phase == .inactive {
                    persistShellState()
                    return
                }
                guard phase == .active else { return }
                if place == .twitch {
                    NotificationCenter.default.post(name: .twitchBrowseBecameVisible, object: nil)
                }
                scheduleFocusReset(after: 120)
            }

            if top {
                topTabs
            }

            // The rail's own column, which rows scrolled under it disappear beneath. Over the
            // artwork there's none, as in the web app: the icons sit on the art, and the page
            // fades out before reaching them instead (pageEdge).
            if !top && !prefs.flag("artBackground", false) {
                Theme.background
                    .frame(width: Theme.px(80))
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Rail ouvert : fond opaque à 92 % sous les libellés (pas de superposition sur le héros).
            LinearGradient(
                stops: [
                    .init(color: Theme.background.opacity(0.92), location: 0),
                    .init(color: Theme.background.opacity(0.92), location: Self.solidShade / Theme.px(576)),
                    .init(color: Theme.background.opacity(0.55), location: 0.75),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .start,
                endPoint: .end
            )
            .frame(width: Theme.px(576))
            .opacity(open && !top ? 1 : 0)
            .allowsHitTesting(false)
            .ignoresSafeArea()

            if !top {
                rail
            }

        }
        .ignoresSafeArea()
        .focusScope(shellScope)
        .font(Theme.font(Theme.base))
        .foregroundStyle(.white)
        .animation(Motion.ease(Motion.base), value: open)
        .environment(\.musicPlaybackSession, musicPlayback)
        .safeAreaInset(edge: .bottom) {
            if YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
                   hasActiveSession: musicPlayback.model != nil,
                   isFullScreenPresented: musicPlayback.isFullScreenPresented
               ) {
                MusicMiniPlayerView(playback: musicPlayback, focus: $miniPlayerFocused)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: YouTubeQueueCommand.notification)) { notification in
            musicPlayback.handle(notification, session: session, prefs: prefs)
        }
        .onReceive(NotificationCenter.default.publisher(for: MusicNowPlayingNavigation.didClose)) { _ in
            miniPlayerFocused = musicPlayback.model != nil
        }
        .playFlow($choice, restoresPictureInPicture: true, openMusicQueue: openQueueFromMusic) {
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: DeepLink.opened)) { _ in
            Task { await followLink() }
        }
        .task {
            await startOnPage()
            await followLink()
        }
        // Back : voir table en tête de fichier / ShellMenuBehavior.
        .onExitCommand(perform: exitAction)
        .overlay(alignment: .bottom) {
            if exitArmed {
                Text(L("Press Back again to leave"))
                    .font(Theme.font(Theme.base, .medium))
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Color(white: 17 / 255).opacity(0.95), in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.1), lineWidth: Theme.px(1)) }
                    .padding(.bottom, Theme.px(40))
                    .transition(.opacity)
            }
        }
        .overlay {
            if let deepLinkNotice {
                VStack(spacing: Theme.px(16)) {
                    Text(deepLinkNotice)
                        .font(Theme.font(Theme.base))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Theme.px(480))
                    Button(L("OK")) { self.deepLinkNotice = nil }
                        .buttonStyle(SoftPillStyle())
                }
                .padding(Theme.px(32))
                .background(Color(white: 17 / 255).opacity(0.96), in: .rect(cornerRadius: Theme.px(16)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.55).ignoresSafeArea())
                .onExitCommand { self.deepLinkNotice = nil }
            }
        }
        .animation(Motion.ease(Motion.base), value: exitArmed)
    }

    /// Over the artwork, the page fades out across the rail's edge, so rows scrolled left dissolve
    /// before the icons rather than passing under them; elsewhere the rail's column covers them.
    @ViewBuilder private var pageEdge: some View {
        if prefs.flag("artBackground", false) && !top {
            HStack(spacing: 0) {
                Color.clear.frame(width: Theme.px(40))
                LinearGradient(colors: [.clear, .black], startPoint: .start, endPoint: .end)
                    .frame(width: Theme.px(40))
                Color.black
            }
            .ignoresSafeArea()
        } else {
            Color.black.ignoresSafeArea()
        }
    }

    @ViewBuilder private func page(_ place: Place) -> some View {
        switch place {
        case .home: HomeView()
        case .discover: DiscoverView()
        case .twitch: TwitchLiveView()
        case .youtube: YouTubeLinkView(onOpen: openYouTube)
        case .music: MusicView()
        case .live: LiveTVView()
        case .search: SearchView()
        case .account: SettingsView(start: .account)
        case .settings: SettingsView()
        }
    }

    private func openYouTube(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata? = nil) {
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
    private func followLink() async {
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

    private func openDeepLink(_ target: DeepLinkTarget) async {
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

    private func startOnPage() async {
        for wait in [300, 700, 1000] {
            try? await Task.sleep(for: .milliseconds(wait))
            if railFocus != nil { resetFocus(in: shellScope) }
        }
        railLocked = false
    }

    /// Moves focus from the rail to the page just chosen, so the rail closes without a press right.
    /// Focus is re-picked within the whole screen, where the page is the preferred default; a scope
    /// holding only the page wouldn't take focus from the rail. The rail is off meanwhile, so it
    /// can't be picked again, and a second try covers a page still appearing.
    private func scheduleFocusReset(after milliseconds: UInt64) {
        focusResetTask?.cancel()
        focusResetTask = Task {
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            resetFocus(in: shellScope)
        }
    }

    private func leaveRail() {
        railLocked = true
        leaveRailTask?.cancel()
        leaveRailTask = Task {
            for wait in [100, 350] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                guard railFocus != nil else { break }
                resetFocus(in: shellScope)
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            railLocked = false
        }
    }

    /// Tabs across the top in place of the rail (Navigation: Top bar), as the web app's TV top bar:
    /// the places in a pill, with Settings and you at the end.
    private var top: Bool { prefs.tvNavigation == "top" }

    private var topTabs: some View {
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
                if railFocus != nil { leaveRail() }
            }
        }
        .disabled(railLocked)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func places(named: Bool) -> some View {
        HStack(spacing: Theme.px(2)) {
            ForEach(Place.main) { tab($0, named: named || $0 == place) }
        }
        .padding(Theme.px(4))
        .background(Color(white: 17 / 255).opacity(0.85), in: Capsule())
        .fixedSize()
    }

    private func tab(_ item: Place, named: Bool = true) -> some View {
        Button {
            selectPlace(item)
        } label: {
            TopTab(item: item, current: item == place, named: named, avatar: avatarURL)
        }
        .buttonStyle(RailButtonStyle())
        .focused($railFocus, equals: item)
    }

    private var rail: some View {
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
    private var exitAction: (() -> Void)? {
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

    private func entry(_ item: Place) -> some View {
        // You and Settings open the same page; only the one chosen shows as current.
        let current = item == place
        return Button {
            selectPlace(item)
            leaveRail()
        } label: {
            RailEntry(item: item, current: current, open: open, avatar: avatarURL)
        }
        .buttonStyle(RailButtonStyle())
        .focused($railFocus, equals: item)
        .prefersDefaultFocus(current, in: railScope)
        .accessibilityLabel(Text(item.name))
    }

    private var avatarURL: URL? { nil }
}

private struct RailButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// One rail button: 48 px high and fully rounded, the current place filled, the focused one ringed.
private struct RailEntry: View {
    @Environment(\.isFocused) private var focused
    let item: Place
    let current: Bool
    let open: Bool
    let avatar: URL?

    /// An open entry's pill, icon and name together, as the web app's open rail draws it.
    private static let openWidth = Theme.px(232)
    private static let width = Theme.px(56)

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if item == .account {
                    CachedImage(url: avatar) { phase in
                        if case .success(let image) = phase {
                            image.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "person.crop.circle.fill").resizable()
                        }
                    }
                    .frame(width: Theme.px(24), height: Theme.px(24))
                    .clipShape(Circle())
                } else {
                    Image(systemName: item.icon)
                        .font(Theme.symbol(20, weight: current ? .semibold : .regular))
                }
            }
            .frame(width: Theme.px(24))
        }
        .padding(.horizontal, Theme.px(16))
        .frame(width: Self.width, height: Theme.px(48), alignment: .leading)
        .foregroundStyle(current || focused ? Color.white : Theme.gray400)
        // Drawn past the button's own frame, which focus moves are measured from. The page you're
        // on is filled; where the remote is gets the app's focus ring, so the two never look alike.
        .background(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(current ? 0.12 : 0))
                .frame(width: open ? Self.openWidth : Self.width, height: Theme.px(48))
                .overlay {
                    if focused {
                        Capsule()
                            .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                            .padding(-(Theme.ringWidth + Theme.ringOffset))
                    }
                }
        }
        .overlay(alignment: .leading) {
            if open {
                Text(item.name)
                    .font(Theme.font(Theme.base, .medium))
                    .foregroundStyle(current || focused ? Color.white : Theme.gray400)
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: Theme.px(56))
                    .transition(.opacity)
            }
        }
        .focusLift(.button, showsRing: false)
    }
}

/// One tab across the top: its icon and name in a pill, the current one filled, the focused one ringed.
private struct TopTab: View {
    @Environment(\.isFocused) private var focused
    let item: Place
    let current: Bool
    var named = true
    let avatar: URL?

    var body: some View {
        HStack(spacing: Theme.px(8)) {
            if item == .account {
                CachedImage(url: avatar) { phase in
                    if case .success(let image) = phase {
                        image.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "person.crop.circle.fill").resizable()
                    }
                }
                .frame(width: Theme.px(22), height: Theme.px(22))
                .clipShape(Circle())
            } else {
                Image(systemName: item.icon).font(Theme.symbol(14, weight: current ? .semibold : .regular))
                if item != .settings && named {
                    Text(item.name).font(Theme.font(Theme.sm, .medium)).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
        }
        .padding(.horizontal, item == .account || item == .settings || !named ? Theme.px(10) : Theme.px(12))
        .frame(height: Theme.px(40))
        .foregroundStyle(current || focused ? Color.white : Theme.gray400)
        .background(Color.white.opacity(current ? 0.14 : 0), in: Capsule())
        .overlay {
            if focused {
                Capsule()
                    .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                    .padding(-(Theme.ringWidth + Theme.ringOffset))
            }
        }
        .focusLift(.button, showsRing: false)
    }
}

/// A place whose page comes in a later build.
struct ComingSoonView: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(title).font(Theme.font(Theme.xl3, .bold))
            Text(text).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray400)
            Text(L("Coming in a later build.")).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400)
        }
        .padding(Theme.px(40))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Keeps focus somewhere on a page with nothing to press.
        .focusable()
    }
}
