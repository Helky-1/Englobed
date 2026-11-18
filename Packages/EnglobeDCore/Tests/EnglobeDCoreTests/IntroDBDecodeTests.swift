import Foundation
import Testing
@testable import EnglobeDCore

@Test func decodeStartEndSec() throws {
    let json = """
    {"intro":{"start_sec":10,"end_sec":90},"recap":{"start_sec":0,"end_sec":25},
     "outro":{"start_sec":1200,"end_sec":1320},"post_credits":{"start_sec":1320,"end_sec":1400}}
    """
    let segs = try IntroDBDecode.decode(Data(json.utf8))
    #expect(segs.count == 4)
    #expect(segs[0] == IntroDBSegment(type: "Intro", start: 10, end: 90))
    #expect(segs[1].type == "Recap")
    #expect(segs[2].type == "Outro")
    #expect(segs[3].type == "Preview")
}

@Test func decodeStartEndMs() throws {
    let json = #"{"intro":{"start_ms":15000,"end_ms":75000}}"#
    let segs = try IntroDBDecode.decode(Data(json.utf8))
    #expect(segs.count == 1)
    #expect(segs[0].start == 15)
    #expect(segs[0].end == 75)
}

@Test func decodeMissingFieldsYieldsZeroSpanFilteredLater() throws {
    let json = #"{"intro":{},"recap":{"start_sec":1}}"#
    let segs = try IntroDBDecode.decode(Data(json.utf8))
    #expect(segs.count == 2)
    #expect(segs[0].start == 0 && segs[0].end == 0)
}

@Test func decodeEmptyObject() throws {
    let segs = try IntroDBDecode.decode(Data("{}".utf8))
    #expect(segs.isEmpty)
}
