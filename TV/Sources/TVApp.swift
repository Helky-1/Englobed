import AVFoundation
import SwiftUI

@main
struct EnglobeDTVApp: App {
    @State private var session = Session()
    @State private var prefs = Preferences()
    @State private var wash = ArtWash()
    @State private var homeStore = HomeStore()
    @State private var musicPlayback = MusicPlaybackSession()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        AppLog.info("app", "started \(AppInfo.version) on \(AppInfo.deviceModel) tvOS \(UIDevice.current.systemVersion)")
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch session.stage {
                case .needsSignIn:
                    StremioSignInView()
                case .guest:
                    GuestMainView()
                        .environment(session.services)
                case .signedIn:
                    MainView()
                        .environment(session.services)
                        .task { await session.refreshAddons() }
                }
            }
            .id(prefs.themeKey)
            .environment(\.locale, AppLanguage.locale)
            .environment(\.layoutDirection, AppLanguage.rightToLeft ? .rightToLeft : .leftToRight)
            // cardChrome + PerformanceProfileBinder lisent prefs/wash via Environment
            // → doivent rester *sous* les injections (sinon fatal error au 1er frame).
            .cardChromeEnvironment()
            .modifier(PerformanceProfileBinder())
            .environment(session)
            .environment(prefs)
            .environment(wash)
            .environment(homeStore)
            .environment(musicPlayback)
            .preferredColorScheme(.dark)
            .task {
                prefs.loadLocal()
                await YouTubeLocalDataCenter.shared.load()
            }
            .onOpenURL { DeepLink.open($0) }
            .onReceive(NotificationCenter.default.publisher(for: YouTubeLocalDataCenter.didChange)) { _ in
                musicPlayback.apply(queue: YouTubeLocalDataCenter.shared.musicQueue)
            }
            .onChange(of: scenePhase) { _, phase in
                musicPlayback.pauseForBackground(
                    isMusicPlayback: musicPlayback.model?.request.isMusicPlayback ?? false,
                    isEnabled: prefs.youtubeMusicBackgroundAudio,
                    isBackgrounded: phase == .background
                )
                if phase == .background { session.left() } else if phase == .active { session.returned() }
            }
            .onChange(of: session.stage) { _, stage in
                if stage != .signedIn {
                    musicPlayback.stop()
                    homeStore.clear()
                    ImageMemoryCache.clear()
                    session.services.catalogs.clearCache()
                    session.services.metas.clearCache()
                }
            }
            .tint(Theme.ring)
        }
#if DEBUG
        WindowGroup(L("Design system demo")) {
            RefonteDemoView()
                .environment(\.locale, AppLanguage.locale)
                .environment(\.layoutDirection, AppLanguage.rightToLeft ? .rightToLeft : .leftToRight)
                .tint(EnglobedTheme.Design.focus)
                .preferredColorScheme(.dark)
        }
#endif
    }
}

/// A message under a screen, for what went wrong.
struct ErrorText: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45))
                .multilineTextAlignment(.center)
        }
    }
}

/// The sign-in screens' backdrop: the page's black with a faint glow from the top.
struct WelcomeBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Color(red: 30 / 255, green: 32 / 255, blue: 70 / 255).opacity(0.8), .clear],
                center: .top,
                startRadius: 0,
                endRadius: Theme.px(620)
            )
        }
        .ignoresSafeArea()
    }
}

/// A link into the app (`englobed://item/<id>`, `englobed://play/<id>`), from Top Shelf. Kept until
/// the signed-in pages take it, as one can arrive before they're shown.
/// Parsing : `DeepLinkParse` (EnglobeDCore) — froid et app déjà ouverte via `onOpenURL` + notification.
enum DeepLink {
    static let opened = Notification.Name("englobed.deepLink")
    private(set) static var pending: URL?

    static func open(_ url: URL) {
        pending = url
        NotificationCenter.default.post(name: opened, object: nil)
    }

    /// URL en attente, une seule fois (cold start ou lien pendant l’exécution).
    static func takePending() -> URL? {
        defer { pending = nil }
        return pending
    }
}
