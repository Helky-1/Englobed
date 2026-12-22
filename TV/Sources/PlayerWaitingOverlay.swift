import AetherEngineFeatures
import Combine
import SwiftUI

struct PlayerWaitingOverlay: View {
    @ObservedObject var engine: AetherEngine
    let waiting: Bool
    let hasFreezeFrame: Bool

    var body: some View {
        if waiting && !hasFreezeFrame {
            if let fraction = engine.rebufferProgress?.fraction {
                ProgressView(value: fraction).scaleEffect(1.6)
            } else {
                ProgressView().scaleEffect(1.6)
            }
        } else {
            EmptyView()
        }
    }
}
