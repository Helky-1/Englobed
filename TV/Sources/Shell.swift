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

enum Place: String, CaseIterable, Identifiable {
    case account, home, discover, twitch, youtube, music, live, search, settings

    var id: String { rawValue }

    static let sidebar: [Place] = [
        .search, .home, .discover, .live, .youtube, .music, .twitch, .account, .settings
    ]

    /// Pages de démarrage proposées dans les réglages.
    static let startPages: [Place] = [.home, .discover, .twitch, .youtube, .music, .search, .live]

    var name: String {
        switch self {
        case .account: return L("You")
        case .home: return L("Home")
        case .discover: return L("Discover")
        case .twitch: return L("Twitch")
        case .youtube: return L("Videos")
        case .music: return L("Music")
        case .live: return L("Direct")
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

struct MainView: View {
    @State private var place: Place = MainView.initialPlace()
    @State private var mountedPlaces: Set<Place> = [MainView.initialPlace()]
    @State private var paths: [Place: NavigationPath] = [:]
    @State private var choice: VersionChoice?
    @FocusState private var miniPlayerFocused: Bool
    @State private var exitArmed = false
    @State private var exitHint: Task<Void, Never>?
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
            choice: $choice,
            miniPlayerFocused: $miniPlayerFocused,
            exitArmed: $exitArmed,
            exitHint: $exitHint,
            lastPlaceChangeAt: $lastPlaceChangeAt,
            lastPlayOpenAt: $lastPlayOpenAt,
            deepLinkNotice: $deepLinkNotice
        )
    }
}
