import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

struct MainViewContent: View {
    @Binding var place: Place
    @Binding var mountedPlaces: Set<Place>
    @Binding var paths: [Place: NavigationPath]
    let railFocus: FocusState<Place?>.Binding
    @Binding var choice: VersionChoice?
    let miniPlayerFocused: FocusState<Bool>.Binding
    let railScope: Namespace.ID
    let shellScope: Namespace.ID
    @Binding var railLocked: Bool
    @Binding var exitArmed: Bool
    @Binding var exitHint: Task<Void, Never>?
    @Binding var focusResetTask: Task<Void, Never>?
    @Binding var leaveRailTask: Task<Void, Never>?
    @Binding var lastPlaceChangeAt: TimeInterval?
    @Binding var lastPlayOpenAt: TimeInterval?
    @Binding var deepLinkNotice: String?
    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(MusicPlaybackSession.self) var musicPlayback
    @Environment(\.resetFocus) var resetFocus
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var open: Bool { railFocus.wrappedValue != nil }

    init(
        place: Binding<Place>,
        mountedPlaces: Binding<Set<Place>>,
        paths: Binding<[Place: NavigationPath]>,
        railFocus: FocusState<Place?>.Binding,
        choice: Binding<VersionChoice?>,
        miniPlayerFocused: FocusState<Bool>.Binding,
        railScope: Namespace.ID,
        shellScope: Namespace.ID,
        railLocked: Binding<Bool>,
        exitArmed: Binding<Bool>,
        exitHint: Binding<Task<Void, Never>?>,
        focusResetTask: Binding<Task<Void, Never>?>,
        leaveRailTask: Binding<Task<Void, Never>?>,
        lastPlaceChangeAt: Binding<TimeInterval?>,
        lastPlayOpenAt: Binding<TimeInterval?>,
        deepLinkNotice: Binding<String?>
    ) {
        _place = place
        _mountedPlaces = mountedPlaces
        _paths = paths
        self.railFocus = railFocus
        _choice = choice
        self.miniPlayerFocused = miniPlayerFocused
        self.railScope = railScope
        self.shellScope = shellScope
        _railLocked = railLocked
        _exitArmed = exitArmed
        _exitHint = exitHint
        _focusResetTask = focusResetTask
        _leaveRailTask = leaveRailTask
        _lastPlaceChangeAt = lastPlaceChangeAt
        _lastPlayOpenAt = lastPlayOpenAt
        _deepLinkNotice = deepLinkNotice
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
                        .disabled(place != item)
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
            EnglobedRailBackground()
            .frame(width: EnglobedTheme.metrics.railOpenWidth)
            .opacity(open && !top ? 1 : 0)
            .allowsHitTesting(false)
            .ignoresSafeArea()

            if !top {
                rail
            }

        }
        .ignoresSafeArea(place == .youtube || place == .music ? [] : .all)
        .focusScope(shellScope)
        .font(Theme.font(Theme.base))
        .foregroundStyle(.white)
        .animation(Motion.ease(Motion.base), value: open)
        .safeAreaInset(edge: .bottom) {
            if YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
                   hasActiveSession: musicPlayback.model != nil,
                   isFullScreenPresented: musicPlayback.isFullScreenPresented
               ) {
                MusicMiniPlayerView(
                    playback: musicPlayback,
                    focus: miniPlayerFocused,
                    openQueue: openQueueFromMusic
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: YouTubeQueueCommand.notification)) { notification in
            musicPlayback.handle(notification, session: session, prefs: prefs)
        }
        .onReceive(NotificationCenter.default.publisher(for: MusicNowPlayingNavigation.didClose)) { _ in
            miniPlayerFocused.wrappedValue = musicPlayback.model != nil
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

}
