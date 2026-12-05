import SwiftUI

extension SettingsView {
    @ViewBuilder var interfaceSettings: some View {
        section(nil, note: nil) {
            toggle(
                L("Mode Allégé"),
                key: "interface.lightMode",
                fallback: false,
                help: SettingsHelpModel.copy("interface.lightMode")
            )
            row(L("Navigation"), value: prefs.tvNavigation == "top" ? L("Top bar") : L("Rail")) {
                chooser = Chooser(title: L("Navigation"), options: [(L("Rail"), "rail"), (L("Top bar"), "top")],
                                  current: prefs.tvNavigation) { prefs.tvNavigation = $0 }
            }
            row(L("Start page"), value: Place(rawValue: prefs.startPage)?.name ?? Place.home.name) {
                chooser = Chooser(
                    title: L("Start page"),
                    options: Place.startPages.map { ($0.name, $0.rawValue) },
                    current: prefs.startPage
                ) { prefs.startPage = $0 }
            }
            toggle(L("Merge continue watching and next up"), key: "mergeNextUp", fallback: false)
            row(L("Card previews"), value: prefs.cardPreviews ? L("On") : L("Off")) { prefs.cardPreviews.toggle() }
            if prefs.cardPreviews {
                row(L("Trailers in card previews"), value: prefs.cardTrailers ? L("On") : L("Off")) { prefs.cardTrailers.toggle() }
                row(L("Trailer sound"), value: prefs.trailerSound ? L("On") : L("Off")) { prefs.trailerSound.toggle() }
            }
            toggle(L("Combine movie and show results"), key: "combineSearch", fallback: false)
            toggle(L("Blur episodes you haven't started"), key: "blurSpoilers", fallback: false)
            synced(L("Poster size"), key: "posterSize", fallback: "medium",
                   options: [(L("Small"), "small"), (L("Medium"), "medium"), (L("Large"), "large")])
            synced(L("Poster text"), key: "posterText", fallback: "title,year",
                   options: [(L("Title and year"), "title,year"), (L("Title"), "title"), (L("Year"), "year"), (L("None"), "none")])
            row(L("Prevent accidental exit"), value: prefs.preventAccidentalExit ? L("On") : L("Off")) {
                prefs.preventAccidentalExit.toggle()
            }
            note(prefs.preventAccidentalExit
                ? L("Back on Home shows “Press Back again to leave”, and only a second press leaves the app.")
                : L("Back on Home leaves the app straight away."))
        }
        // The web app's Language card: its language and clock, synced.
        section(L("Language"), note: L("Titles and synopses follow Stremio addons and metadata language.")) {
            synced(L("App language"), key: "language", fallback: "auto",
                   options: [(L("System (%@)", AppLanguage.name(AppLanguage.system)), "auto")]
                       + AppLanguage.catalogues.map { (AppLanguage.name($0.id), $0.id) }
                           .sorted { $0.0.localizedCompare($1.0) == .orderedAscending })
            synced(L("Time format"), key: "timeFormat", fallback: "auto",
                   options: [(L("Automatic"), "auto"), (L("12-hour"), "12"), (L("24-hour"), "24")])
        }
    }

    @ViewBuilder var themeSettings: some View {
        section(nil, note: L("Kept on this Apple TV.")) {
            synced(L("Accent colour"), key: "accentColor", fallback: "",
                   options: [(L("Default"), ""), (L("Blue"), "#3b82f6"), (L("Sky"), "#0ea5e9"), (L("Teal"), "#14b8a6"),
                             (L("Green"), "#22c55e"), (L("Amber"), "#f59e0b"), (L("Orange"), "#f97316"), (L("Red"), "#ef4444"),
                             (L("Pink"), "#ec4899"), (L("Violet"), "#8b5cf6")])
            toggle(L("Background from artwork"), key: "artBackground", fallback: false)
            synced(L("Background"), key: "backgroundColor", fallback: "",
                   options: [(L("Default"), ""), (L("Black"), "#000000"), (L("Charcoal"), "#1c1c1f"), (L("Slate"), "#1e2836"),
                             (L("Navy"), "#0a1846"), (L("Plum"), "#24102e"), (L("Forest"), "#0c2018"), (L("Maroon"), "#2a0c12")])
        }
    }
}
