import SwiftUI

struct YouTubeLinkView: View {
    @Environment(Preferences.self) private var prefs
    @Namespace private var scope

    var body: some View {
        Group {
            if prefs.youtubeLegacyNavigation {
                YouTubeLegacyBrowserView()
            } else {
                YouTubeBrowserView()
            }
        }
        .mediaEdgeToEdge()
        .focusScope(scope)
    }
}
