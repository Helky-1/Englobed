import SwiftUI

struct MusicSleepTimerLabel: View {
    let minutes: Int?
    let remainingSeconds: () -> TimeInterval

    var body: some View {
        if minutes == nil {
            Text(L("Sleep timer"))
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(musicSleepTimerValue(
                    minutes: minutes,
                    remainingSeconds: remainingSeconds()
                ) ?? L("Sleep timer"))
                    .monospacedDigit()
            }
        }
    }
}
