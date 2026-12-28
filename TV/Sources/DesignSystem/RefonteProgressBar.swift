import SwiftUI

struct RefonteProgressBar: View {
    let progress: Double
    var height: CGFloat = 7
    var trackColor: Color = EnglobedTheme.Design.progressTrack
    var fillColor: Color = EnglobedTheme.Design.primaryText

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                Capsule()
                    .fill(fillColor)
                    .frame(width: proxy.size.width * CGFloat(clampedProgress))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0 }
        return min(1, max(0, progress))
    }
}

#if DEBUG
#Preview {
    RefonteProgressBar(progress: 0.35, height: 10)
        .frame(width: 130)
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
