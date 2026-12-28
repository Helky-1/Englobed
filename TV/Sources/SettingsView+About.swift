import SwiftUI

extension SettingsView {
    @ViewBuilder var aboutSettings: some View {
        section(nil, note: nil) {
            fact(L("App"), "EnglobeD \(AppInfo.version)")
            if let newer {
                fact(L("Update"), L("Version %@ is out. Install it the way you installed this copy.", newer))
            }
            fact(L("Player"), AppInfo.player)
            note(L("EnglobeD — app Apple TV native (Stremio, IPTV, Twitch). Fork AGPL-3.0 d’aiostreams-ios (partie TV). AetherEngine LGPL-3.0, FFmpeg LGPL-2.1+, libdovi et Anime4K (Copyright (c) 2019-2021 bloc97) MIT, police Inter sous SIL Open Font License. Non affilié à Stremio, Twitch, AIOStreams ou AetherEngine."))
            note(L("This product uses the TMDB API but is not endorsed or certified by TMDB."))
        }
        section(L("Diagnostics"), note: L("Compteurs IntroDB (mémoire, session courante).")) {
            IntroDBDiagnosticsRow()
        }
    }
}

/// Compteurs IntroDB (session) — section Diagnostics À propos.
struct IntroDBDiagnosticsRow: View {
    @State private var summary = "…"

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Text(L("IntroDB"))
                .font(EnglobedTheme.Design.font(.body, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            Spacer(minLength: EnglobedTheme.Design.space16)
            Text(summary)
                .font(EnglobedTheme.Design.mono(.caption1, .medium))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, EnglobedTheme.Design.space24)
        .padding(.vertical, EnglobedTheme.Design.space16)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .task(id: "introdb-statistics") {
            summary = await IntroDB.statsSummary()
        }
    }
}
