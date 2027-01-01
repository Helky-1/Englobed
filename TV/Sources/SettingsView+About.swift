import SwiftUI

extension SettingsView {
    @ViewBuilder var aboutSettings: some View {
        section(nil, note: nil) {
            fact(L("App"), "EnglobeD \(AppInfo.version)")
            if let newer {
                fact(L("Update"), L("Version %@ is out. Install it the way you installed this copy.", newer))
            }
            fact(L("Player"), AppInfo.player)
            note(L("EnglobeD — native Apple TV app (Stremio, IPTV, Twitch). AGPL-3.0 fork of aiostreams-ios (TV part). AetherEngine LGPL-3.0, FFmpeg LGPL-2.1+, libdovi and Anime4K (Copyright (c) 2019-2021 bloc97) MIT, Inter font under SIL Open Font License. Not affiliated with Stremio, Twitch, AIOStreams or AetherEngine."))
            note(L("This product uses the TMDB API but is not endorsed or certified by TMDB."))
        }
        section(L("Diagnostics"), note: L("IntroDB counters (memory, current session).")) {
            IntroDBDiagnosticsRow()
        }
    }
}

/// Compteurs IntroDB (session) — section Diagnostics À propos.
struct IntroDBDiagnosticsRow: View {
    @State private var summary = "…"

    var body: some View {
        HStack(spacing: EnglobedDesign.space16) {
            Text(L("IntroDB"))
                .font(EnglobedDesign.font(.body, .semibold))
                .foregroundStyle(EnglobedDesign.primaryText)
            Spacer(minLength: EnglobedDesign.space16)
            Text(summary)
                .font(EnglobedDesign.mono(.caption1, .medium))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, EnglobedDesign.space24)
        .padding(.vertical, EnglobedDesign.space16)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .task(id: "introdb-statistics") {
            summary = await IntroDB.statsSummary()
        }
    }
}
