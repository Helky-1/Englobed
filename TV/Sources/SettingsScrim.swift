import SwiftUI

struct SettingsScrim: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        (reduceTransparency ? EnglobedTheme.Design.background : Color.black.opacity(0.72))
            .ignoresSafeArea()
    }
}
