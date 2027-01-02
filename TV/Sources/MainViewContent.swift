import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

struct MainViewContent: View {
    @State private var deepLinkGeneration = 0
    @Binding var place: Place
    @Binding var mountedPlaces: Set<Place>
    @Binding var paths: [Place: NavigationPath]
    @Binding var choice: VersionChoice?
    let miniPlayerFocused: FocusState<Bool>.Binding
    @Binding var exitArmed: Bool
    @Binding var exitHint: Task<Void, Never>?
    @Binding var lastPlaceChangeAt: TimeInterval?
    @Binding var lastPlayOpenAt: TimeInterval?
    @Binding var deepLinkNotice: String?
    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(MusicPlaybackSession.self) var musicPlayback
    @Environment(\.scenePhase) var scenePhase

    init(
        place: Binding<Place>,
        mountedPlaces: Binding<Set<Place>>,
        paths: Binding<[Place: NavigationPath]>,
        choice: Binding<VersionChoice?>,
        miniPlayerFocused: FocusState<Bool>.Binding,
        exitArmed: Binding<Bool>,
        exitHint: Binding<Task<Void, Never>?>,
        lastPlaceChangeAt: Binding<TimeInterval?>,
        lastPlayOpenAt: Binding<TimeInterval?>,
        deepLinkNotice: Binding<String?>
    ) {
        _place = place
        _mountedPlaces = mountedPlaces
        _paths = paths
        _choice = choice
        self.miniPlayerFocused = miniPlayerFocused
        _exitArmed = exitArmed
        _exitHint = exitHint
        _lastPlaceChangeAt = lastPlaceChangeAt
        _lastPlayOpenAt = lastPlayOpenAt
        _deepLinkNotice = deepLinkNotice
    }

    var body: some View {
        ZStack {
            WashBackground()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            TabView(selection: tabSelection) {
                ForEach(Place.sidebar) { item in
                    NavigationStack(path: path(item)) {
                        sidebarPage(item)
                    }
                    .environment(\.isShellPlaceActive, place == item)
                    .tabItem { Label(item.name, systemImage: item.icon) }
                    .tag(item)
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .background(Color.clear)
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
            .onChange(of: place) { _, new in
                disarmExit()
                mountedPlaces.insert(new)
                persistShellState()
                if new == .twitch {
                    NotificationCenter.default.post(name: .twitchBrowseBecameVisible, object: nil)
                }
            }
            .onChange(of: paths[place]?.count) { _, _ in
                disarmExit()
            }
            .onChange(of: choice?.id) { _, id in
                guard id != nil else { return }
                disarmExit()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background || phase == .inactive {
                    disarmExit()
                    persistShellState()
                    return
                }
                guard phase == .active else { return }
                if place == .twitch {
                    NotificationCenter.default.post(name: .twitchBrowseBecameVisible, object: nil)
                }
            }
        }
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
        .onReceive(NotificationCenter.default.publisher(for: YouTubeQueueCommand.musicNotification)) { notification in
            musicPlayback.handle(notification, session: session, prefs: prefs)
        }
        .onReceive(NotificationCenter.default.publisher(for: MusicNowPlayingNavigation.didClose)) { _ in
            miniPlayerFocused.wrappedValue = musicPlayback.model != nil
        }
        .playFlow($choice, restoresPictureInPicture: true, openMusicQueue: openQueueFromMusic) {
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: DeepLink.opened)) { _ in
            disarmExit()
            deepLinkGeneration &+= 1
        }
        .task(id: deepLinkGeneration) {
            await followLink()
        }
        .onExitCommand(perform: exitAction)
        .overlay(alignment: .bottom) {
            if exitArmed {
                Text(L("Press Back again to leave"))
                    .font(EnglobedDesign.font(.body, .medium))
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
                VStack(spacing: EnglobedDesign.space24) {
                    Text(deepLinkNotice)
                        .font(EnglobedDesign.font(.body))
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
}
