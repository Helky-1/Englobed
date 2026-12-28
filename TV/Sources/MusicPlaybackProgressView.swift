import SwiftUI

struct MusicPlaybackProgressView: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let chapters: [PlayerChapter]
    let showTimeLeft: Bool

    private let chapterSpacing: CGFloat = 6

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space16) {
            GeometryReader { geometry in
                if chapters.isEmpty {
                    RefonteProgressBar(progress: progress, height: 10)
                } else {
                    HStack(spacing: chapterSpacing) {
                        ForEach(chapters.indices, id: \.self) { index in
                            RefonteProgressBar(
                                progress: chapterProgress(at: index),
                                height: 10
                            )
                            .frame(width: chapterWidth(at: index, totalWidth: geometry.size.width))
                        }
                    }
                }
            }
            .frame(height: 10)
            .accessibilityElement()
            .accessibilityLabel(Text(L("Playback")))
            .accessibilityValue(Text(progressAccessibilityValue))

            HStack {
                Text(MediaFormat.clock(seconds: playhead))
                Spacer()
                Text(remainingTime)
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
            }
            .font(EnglobedTheme.Design.mono(.caption1, .medium))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .monospacedDigit()
            .accessibilityHidden(true)
        }
    }

    private var playhead: Double {
        scrub.target ?? clock.position
    }

    private var progress: Double {
        guard clock.duration > 0 else { return 0 }
        return min(1, max(0, playhead / clock.duration))
    }

    private var remainingTime: String {
        if showTimeLeft {
            return "-" + MediaFormat.clock(seconds: max(clock.duration - playhead, 0))
        }
        return MediaFormat.clock(seconds: clock.duration)
    }

    private var progressAccessibilityValue: String {
        String(format: "%.0f %%", progress * 100)
    }

    private func chapterWidth(at index: Int, totalWidth: CGFloat) -> CGFloat {
        let availableWidth = max(totalWidth - chapterSpacing * CGFloat(chapters.count - 1), 0)
        guard clock.duration > 0 else { return availableWidth / CGFloat(chapters.count) }
        return availableWidth * CGFloat(chapterDuration(at: index) / clock.duration)
    }

    private func chapterProgress(at index: Int) -> Double {
        let duration = chapterDuration(at: index)
        guard duration > 0 else { return 0 }
        return min(1, max(0, (playhead - chapters[index].start) / duration))
    }

    private func chapterDuration(at index: Int) -> Double {
        let start = chapters[index].start
        let end = index + 1 < chapters.count ? chapters[index + 1].start : clock.duration
        return max(end - start, 0)
    }
}
