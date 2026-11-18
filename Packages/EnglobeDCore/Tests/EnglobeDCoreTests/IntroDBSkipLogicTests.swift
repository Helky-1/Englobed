import Foundation
import Testing
@testable import EnglobeDCore

@Test func visibleSegmentRespectsRangeAndConsumed() {
    // Ordre prod = tri par `start` (validate) ; `.first` gagne en chevauchement.
    let segs = [
        IntroDBSegment(type: "Recap", start: 0, end: 25),
        IntroDBSegment(type: "Intro", start: 10, end: 90),
    ]
    #expect(IntroDBSkipLogic.visibleSegment(position: 5, segments: segs, consumed: [])?.type == "Recap")
    #expect(IntroDBSkipLogic.visibleSegment(position: 20, segments: segs, consumed: [])?.type == "Recap")
    #expect(IntroDBSkipLogic.visibleSegment(position: 50, segments: segs, consumed: [])?.type == "Intro")
    #expect(IntroDBSkipLogic.visibleSegment(position: 89.5, segments: segs, consumed: []) == nil)
    #expect(IntroDBSkipLogic.visibleSegment(
        position: 50, segments: segs, consumed: ["Intro:10.000"]
    ) == nil)
}

@Test func reclaimConsumedOnSeekBeforeStart() {
    let segs = [IntroDBSegment(type: "Intro", start: 10, end: 90)]
    let consumed: Set<String> = ["Intro:10.000"]
    let reclaimed = IntroDBSkipLogic.reclaimConsumed(position: 5, segments: segs, consumed: consumed)
    #expect(reclaimed.isEmpty)
    let still = IntroDBSkipLogic.reclaimConsumed(position: 40, segments: segs, consumed: consumed)
    #expect(still.contains("Intro:10.000"))
}

@Test func seekTargetNeverPastDuration() {
    #expect(IntroDBSkipLogic.seekTarget(end: 500, duration: 400) == 399)
    #expect(IntroDBSkipLogic.seekTarget(end: 100, duration: 400) == 100)
}

@Test func endsEpisodeNearTail() {
    let outro = IntroDBSegment(type: "Outro", start: 1100, end: 1190)
    #expect(IntroDBSkipLogic.endsEpisode(outro, duration: 1200))
    #expect(!IntroDBSkipLogic.endsEpisode(outro, duration: 2000))
}
