import EnglobeDCore
import SwiftUI

func playerClockLabel(_ seconds: Double) -> String {
    MediaFormat.clock(seconds: seconds)
}

struct PlaybackTimeLabel: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let showTimeLeft: Bool

    var body: some View {
        let at = scrub.target ?? clock.position
        HStack {
            Text(playerClockLabel(at))
            Spacer()
            Text(showTimeLeft
                 ? "-" + playerClockLabel(max(clock.duration - at, 0))
                 : playerClockLabel(clock.duration))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
        }
        .font(EnglobedTheme.Design.mono(.body, .medium))
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

struct ProgressTrack: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let chapters: [PlayerChapter]
    let focused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let chapterSpacing: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let playhead = scrub.target ?? clock.position
            ZStack(alignment: .leading) {
                segments(width: width, playhead: playhead)
                Circle()
                    .fill(EnglobedTheme.Design.primaryText)
                    .frame(width: 14, height: 14)
                    .offset(x: share(playhead, width: width) - 7)
                    .opacity(focused || scrub.target != nil ? 1 : 0)
            }
            .frame(height: 12)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: focused)
        .animation(
            scrub.target == nil ? EnglobedTheme.Design.animation(reduceMotion: reduceMotion) : nil,
            value: clock.position
        )
        .accessibilityElement()
        .accessibilityLabel(Text(L("Playback")))
        .accessibilityValue(Text(progressAccessibilityValue))
    }

    @ViewBuilder
    private func segments(width: CGFloat, playhead: Double) -> some View {
        if chapters.isEmpty {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.30))
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: share(clock.buffered, width: width))
                Capsule()
                    .fill(EnglobedTheme.Design.primaryText)
                    .frame(width: share(playhead, width: width))
            }
        } else {
            HStack(spacing: chapterSpacing) {
                ForEach(Array(chapters.enumerated()), id: \.element.id) { index, _ in
                    let segmentWidth = chapterWidth(at: index, totalWidth: width)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.30))
                        Capsule()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: segmentWidth * CGFloat(fraction(of: clock.buffered, at: index)))
                        Capsule()
                            .fill(EnglobedTheme.Design.primaryText)
                            .frame(width: segmentWidth * CGFloat(fraction(of: playhead, at: index)))
                    }
                    .frame(width: segmentWidth)
                }
            }
        }
    }

    var progressAccessibilityValue: String {
        let playhead = scrub.target ?? clock.position
        let percent: Int
        if clock.duration > 0 {
            percent = Int((min(max(playhead / clock.duration, 0), 1) * 100).rounded())
        } else {
            percent = 0
        }
        return "\(percent) %"
    }

    private func share(_ seconds: Double, width: CGFloat) -> CGFloat {
        guard clock.duration > 0 else { return 0 }
        return CGFloat(min(max(seconds / clock.duration, 0), 1)) * width
    }

    private func chapterWidth(at index: Int, totalWidth: CGFloat) -> CGFloat {
        let available = max(totalWidth - chapterSpacing * CGFloat(chapters.count - 1), 0)
        guard clock.duration > 0 else { return available / CGFloat(chapters.count) }
        return available * CGFloat(chapterDuration(at: index) / clock.duration)
    }

    private func fraction(of seconds: Double, at index: Int) -> Double {
        let duration = chapterDuration(at: index)
        guard duration > 0 else { return 0 }
        return min(1, max(0, (seconds - chapters[index].start) / duration))
    }

    private func chapterDuration(at index: Int) -> Double {
        let start = chapters[index].start
        let end = index + 1 < chapters.count ? chapters[index + 1].start : clock.duration
        return max(end - start, 0)
    }
}

struct ScrubPreviewOverlay: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let chapters: [PlayerChapter]

    private static let previewWidth: CGFloat = 320
    private static let previewHeight: CGFloat = 260

    var body: some View {
        if let target = scrub.target {
            GeometryReader { geometry in
                let width = geometry.size.width
                let at = clock.duration > 0 ? CGFloat(min(max(target / clock.duration, 0), 1)) * width : 0
                let x = min(max(at - Self.previewWidth / 2, 0), max(width - Self.previewWidth, 0))
                let chapterTitle = ChapterAtPosition.title(
                    chapters: chapters.map { ChapterStart(title: $0.name, start: $0.start) },
                    at: target
                )
                VStack(spacing: EnglobedTheme.Design.space8) {
                    if let image = scrub.preview {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: Self.previewWidth, height: Self.previewWidth * 9 / 16)
                            .background(Color.black)
                            .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                            .overlay {
                                RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
                                    .stroke(EnglobedTheme.Design.border, lineWidth: 1)
                            }
                    }
                    VStack(spacing: EnglobedTheme.Design.space8) {
                        HStack(spacing: EnglobedTheme.Design.space16) {
                            Text(playerClockLabel(target))
                                .font(EnglobedTheme.Design.mono(.body, .semibold))
                                .monospacedDigit()
                            if scrub.speed != 0 {
                                HStack(spacing: EnglobedTheme.Design.space8) {
                                    Image(systemName: scrub.speed > 0 ? "forward.fill" : "backward.fill")
                                        .font(EnglobedTheme.Design.icon(30, .semibold))
                                    Text(verbatim: "\(abs(scrub.speed))×")
                                        .font(EnglobedTheme.Design.mono(.caption1, .semibold))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                            }
                        }
                        if let chapterTitle, !chapterTitle.isEmpty {
                            Text(chapterTitle)
                                .font(EnglobedTheme.Design.font(.caption1, .medium))
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: Self.previewWidth - EnglobedTheme.Design.space24)
                        }
                    }
                    .padding(.horizontal, EnglobedTheme.Design.space16)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .background(EnglobedTheme.Design.opaqueSurface, in: Capsule())
                }
                .frame(width: Self.previewWidth, height: Self.previewHeight, alignment: .bottom)
                .offset(x: x, y: -Self.previewHeight - EnglobedTheme.Design.space16)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}
