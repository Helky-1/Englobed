import SwiftUI

/// The settings' pages, as the web app's settings tabs, in its Watching and App groups.
enum SettingsPage: String, CaseIterable, Identifiable {
    case playback, audio, subtitles, interface, theme, account, iptv, youtube, youtubeMusic, data, about

    var id: String { rawValue }
    var watching: Bool { self == .playback || self == .audio || self == .subtitles }
    /// Pages dont le panneau d’aide à droite est réservé (largeur fixe).
    var showsHelp: Bool {
        switch self {
        case .data: return true
        default: return false
        }
    }

    var name: String {
        switch self {
        case .playback: return L("Playback")
        case .audio: return L("Audio")
        case .subtitles: return L("Subtitles")
        case .interface: return L("Interface")
        case .theme: return L("Theme")
        case .account: return L("Account")
        case .iptv: return L("IPTV")
        case .youtube: return L("YouTube")
        case .youtubeMusic: return L("YouTube Music")
        case .data: return L("Données")
        case .about: return L("About")
        }
    }

    var detail: String {
        switch self {
        case .playback: return L("Next episode, controls and players")
        case .audio: return L("Language and output")
        case .subtitles: return L("Language and how subtitles look")
        case .interface: return L("Language, home, grids and episodes")
        case .theme: return L("Colours and background")
        case .account: return L("Who you are signed in as")
        case .iptv: return L("Fournisseurs, format du flux, stabilité")
        case .youtube: return L("Playback, history and recommendations")
        case .youtubeMusic: return L("Audio playback, lyrics and favorites")
        case .data: return L("Cache app, bibliothèque et réimport Stremio")
        case .about: return L("Versions and links")
        }
    }

    var icon: String {
        switch self {
        case .playback: return "play.circle"
        case .audio: return "speaker.wave.2"
        case .subtitles: return "captions.bubble"
        case .interface: return "square.grid.2x2"
        case .theme: return "paintpalette"
        case .account: return "person"
        case .iptv: return "play.tv"
        case .youtube: return "play.rectangle"
        case .youtubeMusic: return "music.note"
        case .data: return "externaldrive"
        case .about: return "info.circle"
        }
    }
}
