import SwiftUI
import YouTubeKit

struct YouTubeReturnToLiveButton: View {
    @Bindable var state: PlayerLiveState
    let isEnabled: Bool
    var focus: FocusState<PlayerFocus?>.Binding
    let action: () -> Void

    @ViewBuilder var body: some View {
        if isEnabled && YouTubeDVRPolicy.shouldShowReturnToLive(
            behindLiveSeconds: state.behindLiveSeconds,
            isAtLiveEdge: state.isAtLiveEdge,
            range: state.range
        ) {
            PlayerCapsuleButton(label: L("Return to live"), action: action)
                .focused(focus, equals: .liveEdge)
        }
    }
}
