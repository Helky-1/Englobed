import SwiftUI

struct SettingsScrim: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        (reduceTransparency ? EnglobedDesign.background : Color.black.opacity(0.72))
            .ignoresSafeArea()
    }
}
