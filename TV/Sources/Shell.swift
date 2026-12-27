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
        case .music: return L("YouTube Music")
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
    @State private var place: Place = MainView.initialPlace()
    @State private var mountedPlaces: Set<Place> = [MainView.initialPlace()]
    @State private var paths: [Place: NavigationPath] = [:]
    @FocusState private var railFocus: Place?
    @State private var choice: VersionChoice?
    @FocusState private var miniPlayerFocused: Bool
    @Namespace private var railScope
    @Namespace private var shellScope
    @State private var railLocked = true
    @State private var exitArmed = false
    @State private var exitHint: Task<Void, Never>?
    @State private var focusResetTask: Task<Void, Never>?
    @State private var leaveRailTask: Task<Void, Never>?
    @State private var lastPlaceChangeAt: TimeInterval?
    @State private var lastPlayOpenAt: TimeInterval?
    @State private var deepLinkNotice: String?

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


    var body: some View {
        MainViewContent(
            place: $place,
            mountedPlaces: $mountedPlaces,
            paths: $paths,
            railFocus: $railFocus,
            choice: $choice,
            miniPlayerFocused: $miniPlayerFocused,
            railScope: railScope,
            shellScope: shellScope,
            railLocked: $railLocked,
            exitArmed: $exitArmed,
            exitHint: $exitHint,
            focusResetTask: $focusResetTask,
            leaveRailTask: $leaveRailTask,
            lastPlaceChangeAt: $lastPlaceChangeAt,
            lastPlayOpenAt: $lastPlayOpenAt,
            deepLinkNotice: $deepLinkNotice
        )
    }
}

struct RailButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// One rail button: 48 px high and fully rounded, the current place filled, the focused one ringed.
struct RailEntry: View {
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
struct TopTab: View {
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
