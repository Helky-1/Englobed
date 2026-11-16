import StremioKit
import SwiftUI

/// The places the rail leads to (EnglobeD : Home, Discover, Twitch, Search, Calendar, Live TV, Settings).
enum Place: String, CaseIterable, Identifiable {
    case account, home, discover, twitch, live, search, calendar, settings

    var id: String { rawValue }

    static let main: [Place] = [.home, .discover, .twitch, .search, .calendar, .live]

    /// Pages de démarrage proposées dans les réglages.
    static let startPages: [Place] = [.home, .discover, .twitch, .search, .calendar, .live]

    var name: String {
        switch self {
        case .account: return L("You")
        case .home: return L("Home")
        case .discover: return L("Discover")
        case .twitch: return L("Twitch")
        case .live: return L("Live TV")
        case .search: return L("Search")
        case .calendar: return L("Calendar")
        case .settings: return L("Settings")
        }
    }

    var icon: String {
        switch self {
        case .account: return "person.crop.circle"
        case .home: return "house"
        case .discover: return "square.grid.2x2"
        case .twitch: return "dot.radiowaves.left.and.right"
        case .live: return "play.tv"
        case .search: return "magnifyingglass"
        case .calendar: return "calendar"
        case .settings: return "gearshape"
        }
    }
}

/// The web app's TV layout with its default navigation, the docked rail: icons down the
/// side that open out with names, over a shade, while the rail has focus.
struct MainView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    /// Opens on the start page; Live TV falls back to Home on a server without it.
    @State private var place: Place = Place(rawValue: UserDefaults.standard.string(forKey: "app.startPage") ?? "") ?? .home
    /// Places already opened once: kept alive so returning does not remount (no full Home reload).
    @State private var mountedPlaces: Set<Place> = {
        let start = Place(rawValue: UserDefaults.standard.string(forKey: "app.startPage") ?? "") ?? .home
        return [start]
    }()
    @State private var paths: [Place: NavigationPath] = [:]
    @FocusState private var railFocus: Place?
    /// What a card's menu asked to play, from any page.
    @State private var choice: VersionChoice?
    @Namespace private var railScope
    /// The whole screen, rail and page, which focus is re-picked within after a rail choice.
    @Namespace private var shellScope
    @Environment(\.resetFocus) private var resetFocus
    /// Briefly true after a rail choice, so focus leaves the rail for the page; and at launch,
    /// so the app opens with the rail shut and focus on Home.
    @State private var railLocked = true
    /// A first Back on Home, which a second within a couple of seconds follows to leave.
    @State private var exitArmed = false
    @State private var exitHint: Task<Void, Never>?

    private var open: Bool { railFocus != nil }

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
                        .opacity(place == item ? 1 : 0)
                        .allowsHitTesting(place == item)
                        .accessibilityHidden(place != item)
                        .zIndex(place == item ? 1 : 0)
                    }
                }
            }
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
                Task { choice = await playChoice(for: item, session: session, mode: mode) }
            })
            .padding(.leading, Theme.railInset)
            .padding(.top, Theme.topBarInset)
            .mask { pageEdge }
            .onChange(of: place) { _, new in
                mountedPlaces.insert(new)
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

            // The open rail's shade over the page beside it: solid under the names, so the page's
            // own text can't show through them, then fading out across the page.
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: Self.solidShade / Theme.px(576)),
                    .init(color: .black.opacity(0.7), location: 0.75),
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

            // What others in a watch party do, said briefly.
            PartyToasts()
        }
        .ignoresSafeArea()
        .focusScope(shellScope)
        .font(Theme.font(Theme.base))
        .foregroundStyle(.white)
        .animation(.easeOut(duration: 0.2), value: open)
        .playFlow($choice, restoresPictureInPicture: true) { NotificationCenter.default.post(name: .watchStateChanged, object: nil) }
        .task { await preloadIPTV() }
        .task { await session.readServerKind() }
        // Signed out, or asked who's watching: other devices can't reach this one meanwhile.
        .onDisappear { ServerEvents.shared.stop() }
        .onReceive(NotificationCenter.default.publisher(for: DeepLink.opened)) { _ in
            Task { await followLink() }
        }
        .task {
            await startOnPage()
            await followLink()
            // Jellyfin-only : Party / remote. Stremio n’utilise pas ce chemin.
            if let client = session.client, let userId = session.userId {
                PartyFollow.shared.attach(session)
                ServerEvents.shared.skipStep = Double(prefs.seekStep)
                ServerEvents.shared.pageHandler = { command in Task { await remote(command) } }
                ServerEvents.shared.start(client: client)
                await prefs.load(client: client, userId: userId)
            }
            await openDemoScreen()
        }
        // Back from another place's first page goes Home; from Home, it leaves the app.
        .onExitCommand(perform: exitAction)
        .overlay(alignment: .bottom) {
            if exitArmed {
                Text(L("Press Back again to leave"))
                    .font(Theme.font(Theme.base, .medium))
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Capsule().fill(Color(white: 17 / 255).opacity(0.95)))
                    .overlay(Capsule().stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
                    .padding(.bottom, Theme.px(40))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: exitArmed)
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
        case .live: LiveTVView()
        case .search: SearchView()
        case .calendar: CalendarView()
        case .account: SettingsView(start: .account)
        case .settings: SettingsView()
        }
    }

    /// Live TV IPTV : précharge le catalogue si un compte est configuré.
    private func preloadIPTV() async {
        if IPTVKeychain.isConfigured {
            await IPTVStore.shared.reload()
        }
    }

    /// Screenshot mode only: opens the screen the launch asked for.
    private func openDemoScreen() async {
        guard DemoMode.active else { return }
        let item = await DemoMode.item(session)
        switch DemoMode.screen {
        case "rail":
            try? await Task.sleep(for: .seconds(1))
            railFocus = .home
        case "settings":
            place = .settings
        case "title", "movie":
            if let item { paths[.home] = { var path = NavigationPath(); path.append(Route.item(item)); return path }() }
        case "versions":
            if let item { choice = VersionChoice(item: item, startMs: item.resumeMs, mode: .list) }
        case "player":
            if let item { choice = VersionChoice(item: item, startMs: nil, mode: .straight) }
        default:
            break
        }
    }

    /// Keeps the rail shut while Home loads its first rows, then lets it take focus again. Should
    /// focus have landed on the rail before the page had anything to focus, it's moved over.
    /// A title another device's remote opens or plays here.
    private func remote(_ command: RemoteCommand) async {
        guard let client = session.client, let userId = session.userId else { return }
        let id: String
        switch command {
        case .show(let itemId): id = itemId
        case .play(let itemId, _, _): id = itemId
        default: return
        }
        let found: ItemsResult? = try? await client.get("/Items", ["userId": userId, "Ids": id, "Fields": "Overview,Genres"])
        guard let item = found?.items?.first else { return }
        if case .play(_, let startMs, _) = command {
            // A player closing for it gives way first.
            try? await Task.sleep(for: .milliseconds(800))
            choice = VersionChoice(item: item, startMs: startMs > 0 ? startMs : nil)
        } else {
            var path = paths[place] ?? NavigationPath()
            path.append(Route.item(item))
            paths[place] = path
        }
    }

    /// Opens or plays the title a link names (Top Shelf), from Home.
    private func followLink() async {
        guard let link = DeepLink.take() else { return }
        place = .home
        // Stremio : l’id Top Shelf est l’id meta / épisode.
        var item = Item(id: link.id, name: nil, type: link.id.contains(":") ? "Episode" : "Movie")
        item.aiostreams = ItemExtension(sharedId: link.id)
        item.locationType = "File"
        if link.id.split(separator: ":").count >= 3 {
            item.type = "Episode"
            item.seriesId = StremioMeta.seriesID(fromEpisodeID: link.id)
        } else if session.services.installed.contains(where: {
            ($0.manifest.types ?? []).contains(where: { $0.caseInsensitiveCompare("series") == .orderedSame })
        }) {
            // Heuristique : sans épisode, ouvrir comme série si l’id n’est pas clairement un film.
            item.type = "Series"
        }
        if link.play {
            choice = await playChoice(for: item, session: session)
        } else {
            paths[.home] = NavigationPath([Route.item(item)])
        }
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
    private func leaveRail() {
        railLocked = true
        Task {
            for wait in [100, 350] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard railFocus != nil else { break }
                resetFocus(in: shellScope)
            }
            try? await Task.sleep(for: .milliseconds(300))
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
        // Never wider than the screen, which would push every page off its edges.
        .frame(width: UIScreen.main.bounds.width, height: Theme.topBarInset, alignment: .topLeading)
        .focusSection()
        // Down goes to the page, should the focus engine find nothing straight below a tab.
        .onMoveCommand { direction in
            guard direction == .down else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                if railFocus != nil { leaveRail() }
            }
        }
        .disabled(DemoMode.keepsRailShut || railLocked)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func places(named: Bool) -> some View {
        HStack(spacing: Theme.px(2)) {
            ForEach(Place.main) { tab($0, named: named || $0 == place) }
        }
        .padding(Theme.px(4))
        .background(Capsule().fill(Color(white: 17 / 255).opacity(0.85)))
        .fixedSize()
    }

    private func tab(_ item: Place, named: Bool = true) -> some View {
        Button {
            if item == place { paths[item] = NavigationPath() }
            place = item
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
        .disabled(DemoMode.keepsRailShut || railLocked)
    }

    /// What Back does on a place's first page: from another place, go Home; on Home, leave,
    /// with "Prevent accidental exit" on only at a second press, as the Android TV app asks.
    private var exitAction: (() -> Void)? {
        guard paths[place]?.isEmpty ?? true else { return nil }
        if place != .home { return { place = .home } }
        // Left to the system, Back leaves the app.
        guard prefs.preventAccidentalExit, !exitArmed else { return nil }
        return {
            exitArmed = true
            exitHint?.cancel()
            exitHint = Task {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { exitArmed = false }
            }
        }
    }

    private func entry(_ item: Place) -> some View {
        // You and Settings open the same page; only the one chosen shows as current.
        let current = item == place
        return Button {
            if item == place {
                // Choosing the place you're on goes back to its first page.
                paths[item] = NavigationPath()
            }
            place = item
            leaveRail()
        } label: {
            RailEntry(item: item, current: current, open: open, avatar: avatarURL)
        }
        .buttonStyle(RailButtonStyle())
        .focused($railFocus, equals: item)
        .prefersDefaultFocus(current, in: railScope)
    }

    private var avatarURL: URL? {
        guard let client = session.client, let userId = session.userId else { return nil }
        return client.url("/Users/\(userId)/Images/Primary", ["fillHeight": "96", "quality": "90"])
    }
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
                        .font(.system(size: Theme.px(20), weight: current ? .semibold : .regular))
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
                Image(systemName: item.icon).font(.system(size: Theme.px(14), weight: current ? .semibold : .regular))
                if item != .settings && named {
                    Text(item.name).font(Theme.font(Theme.sm, .medium)).lineLimit(1).fixedSize()
                }
            }
        }
        .padding(.horizontal, item == .account || item == .settings || !named ? Theme.px(10) : Theme.px(12))
        .frame(height: Theme.px(36))
        .foregroundStyle(current || focused ? Color.white : Theme.gray400)
        .background(Capsule().fill(Color.white.opacity(current ? 0.14 : 0)))
        .overlay {
            if focused {
                Capsule()
                    .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                    .padding(-(Theme.ringWidth + Theme.ringOffset))
            }
        }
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
            Text(L("Coming in a later build.")).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray500)
        }
        .padding(Theme.px(40))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Keeps focus somewhere on a page with nothing to press.
        .focusable()
    }
}
