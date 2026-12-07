import Foundation
import Testing
@testable import EnglobeDCore

@Test func chapterAtPositionEmptyAndBeforeFirst() {
    #expect(ChapterAtPosition.title(chapters: [], at: 10) == nil)

    let chapters = [
        ChapterStart(title: "Intro", start: 30),
        ChapterStart(title: "Acte 1", start: 120),
    ]
    #expect(ChapterAtPosition.title(chapters: chapters, at: 0) == nil)
    #expect(ChapterAtPosition.title(chapters: chapters, at: 29.9) == nil)
}

@Test func chapterAtPositionBoundsAndLast() {
    let chapters = [
        ChapterStart(title: "Intro", start: 0),
        ChapterStart(title: "Acte 1", start: 100),
        ChapterStart(title: "Générique", start: 200),
    ]
    #expect(ChapterAtPosition.title(chapters: chapters, at: 0) == "Intro")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 99.9) == "Intro")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 100) == "Acte 1")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 150) == "Acte 1")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 200) == "Générique")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 999) == "Générique")
}

@Test func chapterAtPositionUnsortedInput() {
    let chapters = [
        ChapterStart(title: "B", start: 50),
        ChapterStart(title: "A", start: 10),
    ]
    #expect(ChapterAtPosition.title(chapters: chapters, at: 10) == "A")
    #expect(ChapterAtPosition.title(chapters: chapters, at: 50) == "B")
}
