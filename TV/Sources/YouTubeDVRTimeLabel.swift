import SwiftUI

struct YouTubeDVRTimeLabel: View {
    @Bindable var state: PlayerLiveState

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Text(L("DVR"))
                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .padding(.horizontal, EnglobedTheme.Design.space16)
                .padding(.vertical, EnglobedTheme.Design.space8)
                .background(EnglobedTheme.Design.live, in: Capsule())
            Text(MediaFormat.clock(seconds: state.position))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .monospacedDigit()
            Spacer()
            Text(L("%@ behind the live edge", MediaFormat.clock(seconds: state.behindLiveSeconds)))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .monospacedDigit()
        }
        .font(EnglobedTheme.Design.mono(.body, .medium))
        .accessibilityElement(children: .combine)
    }
}
