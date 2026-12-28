import AetherEngineFeatures
import SwiftUI

extension SettingsView {
    @ViewBuilder var subtitlesSettings: some View {
        section(nil, note: nil) {
            row(L("Subtitle language"), value: listLabel(prefs.languages(list: "SubtitleLanguages", one: "SubtitleLanguagePreference"), none: L("Any"))) {
                chooseLanguage(L("Subtitle language"), list: "SubtitleLanguages", one: "SubtitleLanguagePreference", original: false)
            }
            row(L("Subtitles"), value: modeName(prefs.subtitleMode)) {
                chooser = Chooser(
                    title: L("Subtitles"),
                    options: ["Default", "Smart", "Always", "OnlyForced", "None"].map { (modeName($0), $0) },
                    current: prefs.subtitleMode
                ) { prefs.configure(["SubtitleMode": $0]) }
            }
            if let types = prefs.subtitleTypes {
                row(L("Subtitle types"), value: types.map(\.label).joined(separator: " › ")) {
                    rank(L("Subtitle types"), types.map { ($0.label, $0.rawValue) }) { prefs.configure(["SubtitleTypes": $0]) }
                }
                note(L("When a version has more than one subtitle in your language, the first of these it has shows. Commentary comes last."))
            }
            if let only = prefs.listOnlyMyLanguages {
                configToggle(L("List only my languages"), key: "ListPreferredSubtitlesOnly", on: only)
                note(L("The player's subtitle menu lists subtitles in your languages, ones without a language and the one on. The rest wait under More languages."))
            }
            configToggle(L("Remember picks per show"), key: "RememberSubtitleSelections", on: prefs.rememberSubtitles)
            note(L("Subtitles you pick or turn off while watching a show stay that way for its other episodes. Picking what the settings above would show forgets it."))
        }
        section(L("Subtitle style"), note: L("Kept on this Apple TV.")) {
            synced(L("Size"), key: "subtitleSize", fallback: "normal",
                   options: [(L("Small"), "small"), (L("Normal"), "normal"), (L("Large"), "large"), (L("Huge"), "huge")])
            synced(L("Font"), key: "subtitleFont", fallback: "default",
                   options: [(L("The player's own"), "default"), (L("Sans serif"), "sans-serif"), (L("Serif"), "serif"),
                             (L("Monospace"), "monospace"), (L("Casual"), "casual"), (L("Cursive"), "cursive")])
            synced(L("Text colour"), key: "subtitleColor", fallback: "#ffffff",
                   options: [(L("White"), "#ffffff"), (L("Yellow"), "#ffff00"), (L("Light grey"), "#d1d1d1"),
                             (L("Cyan"), "#00ffff"), (L("Green"), "#00ff00")])
            toggle(L("Bold"), key: "subtitleBold", fallback: false)
            synced(L("Outline"), key: "subtitleOutline", fallback: "normal",
                   options: [(L("None"), "none"), (L("Thin"), "thin"), (L("Normal"), "normal"), (L("Thick"), "thick")])
            synced(L("Outline colour"), key: "subtitleOutlineColor", fallback: "#000000", options: subtitleColours)
            toggle(L("Shadow"), key: "subtitleShadow", fallback: false)
            synced(L("Background"), key: "subtitleBackgroundOpacity", fallback: "0",
                   options: [(L("None"), "0"), (L("Faint"), "25"), (L("Half"), "50"), (L("Strong"), "75"), (L("Solid"), "100")])
            if prefs.number("subtitleBackgroundOpacity", 0) > 0 {
                synced(L("Background colour"), key: "subtitleBackgroundColor", fallback: "#000000", options: subtitleColours)
            }
            synced(L("Height"), key: "subtitlePosition", fallback: "0",
                   options: [(L("Lowest"), "-3"), (L("Normal"), "0"), (L("Raised a little"), "5"), (L("Raised"), "10"), (L("High"), "20")])
            toggle(L("Override styled subtitles"), key: "subtitleOverrideStyled", fallback: false)
            SubtitlePreview(look: prefs.subtitleLook)
                .frame(width: 720, height: 405)
                .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                .padding(EnglobedTheme.Design.space16)
        }
    }

    private var subtitleColours: [(String, String)] {
        [(L("Black"), "#000000"), (L("White"), "#ffffff"), (L("Light grey"), "#d1d1d1"), (L("Yellow"), "#ffff00"),
         (L("Cyan"), "#00ffff"), (L("Green"), "#00ff00")]
    }

    private func modeName(_ mode: String) -> String {
        switch mode {
        case "Smart": return L("Smart: when the audio isn't in your language")
        case "Always": return L("Always")
        case "OnlyForced": return L("Only forced")
        case "None": return L("Off")
        default: return L("Default")
        }
    }
}

/// A line of subtitle in the chosen style, over a dark picture.
struct SubtitlePreview: UIViewRepresentable {
    let look: SubtitleLook

    func makeUIView(context: Context) -> SubtitleOverlayView {
        let view = SubtitleOverlayView()
        view.backgroundColor = UIColor(EnglobedTheme.Design.opaqueSurface)
        view.setCues([SubtitleCuePreview.cue])
        view.setTime(1)
        return view
    }

    func updateUIView(_ view: SubtitleOverlayView, context: Context) {
        view.look = look
    }
}

/// The preview's one line, showing for as long as the preview does.
enum SubtitleCuePreview {
    static let cue = SubtitleCue(id: 0, startTime: 0, endTime: .greatestFiniteMagnitude, body: .text(L("This is how subtitles will look.")))
}
