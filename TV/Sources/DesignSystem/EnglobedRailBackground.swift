import SwiftUI

struct EnglobedRailBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let colors = EnglobedTheme.colors
        let metrics = EnglobedTheme.metrics

        if reduceTransparency {
            colors.background
        } else {
            LinearGradient(
                stops: [
                    .init(color: colors.glass, location: 0),
                    .init(color: colors.glass, location: metrics.railSolidShade / metrics.railOpenWidth),
                    .init(color: colors.glassFade, location: 0.75),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .start,
                endPoint: .end
            )
        }
    }
}
