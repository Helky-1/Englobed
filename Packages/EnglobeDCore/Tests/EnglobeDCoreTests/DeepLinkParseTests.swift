import Foundation
import Testing
@testable import EnglobeDCore

@Test func parsesItemAndPlay() {
    #expect(DeepLinkParse.parse("englobed://item/tt123") == .ok(.item(id: "tt123")))
    #expect(DeepLinkParse.parse("englobed://play/tt:1:2") == .ok(.play(id: "tt:1:2")))
    if case .ok(let target) = DeepLinkParse.parse("englobed://play/abc") {
        #expect(target.shouldPlay)
        #expect(target.id == "abc")
    } else {
        Issue.record("expected ok play")
    }
}

@Test func rejectsInvalidAndMissing() {
    #expect(DeepLinkParse.parse("https://example.com/item/1") == .invalid)
    #expect(DeepLinkParse.parse("englobed://other/tt") == .invalid)
    #expect(DeepLinkParse.parse("englobed://item/") == .missingContent)
    #expect(DeepLinkParse.parse("englobed://play") == .missingContent)
    #expect(DeepLinkParse.parse("not a url") == .invalid)
}
