import SwiftUI

struct YouTubeDVRTimeLabel: View {
    @Bindable var state: PlayerLiveState

    var body: some View {
        HStack(spacing: Theme.px(8)) {
            Text(L("DVR"))
                .font(Theme.font(Theme.xs, .semibold))
                .padding(.horizontal, Theme.px(8))
                .padding(.vertical, Theme.px(3))
                .background(Color.red.opacity(0.85), in: Capsule())
            Text(MediaFormat.clock(seconds: state.position))
                .monospacedDigit()
            Text(L("%@ behind the live edge", MediaFormat.clock(seconds: state.behindLiveSeconds)))
                .foregroundStyle(Theme.gray400)
                .monospacedDigit()
        }
        .font(Theme.font(Theme.sm, .medium))
        .accessibilityElement(children: .combine)
    }
}
