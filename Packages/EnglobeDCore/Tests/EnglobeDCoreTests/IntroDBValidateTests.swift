import Foundation
import Testing
@testable import EnglobeDCore

@Test func rejectsNegativeAndInverted() {
    let result = IntroDBValidate.normalize([
        IntroDBSegment(type: "Intro", start: -1, end: 10),
        IntroDBSegment(type: "Recap", start: 20, end: 10),
    ], duration: 3600)
    #expect(result.segments.isEmpty)
    #expect(result.rejected == 2)
}

@Test func rejectsTooLongAndPastDuration() {
    let result = IntroDBValidate.normalize([
        IntroDBSegment(type: "Intro", start: 0, end: 21 * 60),
        IntroDBSegment(type: "Outro", start: 5000, end: 5100),
    ], duration: 3600)
    #expect(result.segments.isEmpty)
}

@Test func capsEndToDurationAndSorts() {
    let result = IntroDBValidate.normalize([
        IntroDBSegment(type: "Outro", start: 3500, end: 4000),
        IntroDBSegment(type: "Intro", start: 10, end: 80),
    ], duration: 3600)
    #expect(result.segments.count == 2)
    #expect(result.segments[0].type == "Intro")
    #expect(result.segments[1].end == 3600)
}

@Test func detectsMillisecondsMisreadAsSeconds() {
    let result = IntroDBValidate.normalize([
        IntroDBSegment(type: "Intro", start: 10_000, end: 90_000),
    ], duration: 3600)
    #expect(result.segments.isEmpty)
    #expect(!result.warnings.isEmpty)
}

@Test func mergeOverlapsKeepsShorterIntro() {
    var rejected = 0
    let merged = IntroDBValidate.mergeOverlaps([
        IntroDBSegment(type: "Intro", start: 0, end: 100),
        IntroDBSegment(type: "Intro", start: 10, end: 50),
    ], rejected: &rejected)
    #expect(merged.count == 1)
    #expect(merged[0].end - merged[0].start == 40)
}

@Test func mergeSourcesPrefersIntroDBWithinTolerance() {
    let intro = [IntroDBSegment(type: "Intro", start: 0, end: 90)]
    let chapters = [
        IntroDBSegment(type: "Intro", start: 2, end: 88),
        IntroDBSegment(type: "Outro", start: 1200, end: 1300),
    ]
    let merged = IntroDBValidate.mergeSources(introDB: intro, chapters: chapters, includeChapters: true)
    #expect(merged.count == 2)
    #expect(merged.first { $0.type == "Intro" }?.start == 0)
    #expect(merged.contains { $0.type == "Outro" })
}

@Test func introOffsetApplied() {
    let result = IntroDBValidate.normalize(
        [IntroDBSegment(type: "Intro", start: 10, end: 90)],
        duration: 3600,
        offset: 2
    )
    #expect(result.segments[0].start == 12)
    #expect(result.segments[0].end == 92)
}
