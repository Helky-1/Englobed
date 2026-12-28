import AetherEngineFeatures
import Combine
import SwiftUI

struct PlayerWaitingOverlay: View {
    @ObservedObject var engine: AetherEngine
    let waiting: Bool
    let hasFreezeFrame: Bool

    var body: some View {
        PlayerDelayedContent(isLoading: waiting && !hasFreezeFrame) {
            ZStack {
                Color.black
                    .ignoresSafeArea()
                if let fraction = engine.rebufferProgress?.fraction {
                    ProgressView(value: fraction)
                        .tint(EnglobedTheme.Design.accent)
                        .scaleEffect(1.4)
                } else {
                    ProgressView()
                        .tint(EnglobedTheme.Design.accent)
                        .scaleEffect(1.4)
                }
            }
        }
    }
}
