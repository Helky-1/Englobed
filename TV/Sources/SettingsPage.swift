import SwiftUI

/// The settings' pages, as the web app's settings tabs, in its Watching and App groups.
enum SettingsPage: String, CaseIterable, Identifiable {
    case playback, audio, subtitles, interface, theme, account, data, about

    var id: String { rawValue }
    var watching: Bool { self == .playback || self == .audio || self == .subtitles }

    var name: String {
        switch self {
        case .playback: return L("Playback")
        case .audio: return L("Audio")
        case .subtitles: return L("Subtitles")
        case .interface: return L("Interface")
        case .theme: return L("Theme")
        case .account: return L("Account")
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
        case .data: return "externaldrive"
        case .about: return "info.circle"
        }
    }
}
