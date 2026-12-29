import SwiftUI

struct YouTubeDVRTimeLabel: View {
    @Bindable var state: PlayerLiveState

    var body: some View {
        HStack(spacing: EnglobedDesign.space16) {
            Text(L("DVR"))
                .font(EnglobedDesign.font(.caption1, .semibold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .padding(.horizontal, EnglobedDesign.space16)
                .padding(.vertical, EnglobedDesign.space8)
                .background(EnglobedDesign.liveFill, in: Capsule())
            Text(MediaFormat.clock(seconds: state.position))
                .foregroundStyle(EnglobedDesign.primaryText)
                .monospacedDigit()
            Spacer()
            Text(L("%@ behind the live edge", MediaFormat.clock(seconds: state.behindLiveSeconds)))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .monospacedDigit()
        }
        .font(EnglobedDesign.mono(.body, .medium))
        .accessibilityElement(children: .combine)
    }
}
