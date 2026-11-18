import Testing
@testable import EnglobeDCore

@Test func sanitizedPlaceFallsBack() {
    #expect(ShellStateRestore.sanitizedPlace("home") == "home")
    #expect(ShellStateRestore.sanitizedPlace("live") == "live")
    #expect(ShellStateRestore.sanitizedPlace("bogus") == "home")
    #expect(ShellStateRestore.sanitizedPlace(nil, fallback: "discover") == "discover")
}

@Test func loadAndSaveRoundTrip() {
    let strings: [String: String] = [
        ShellStateRestore.placeKey: "live",
        ShellStateRestore.iptvCategoryKey: "sports",
        ShellStateRestore.lastChannelKey: "ch-42",
    ]
    let dicts: [String: [String: String]] = [
        ShellStateRestore.railFocusKey: ["continue": "tt123"],
    ]

    let loaded = ShellStateRestore.load(
        string: { strings[$0] },
        stringArray: { _ in nil },
        dictionary: { dicts[$0] }
    )
    #expect(loaded.place == "live")
    #expect(loaded.iptvCategory == "sports")
    #expect(loaded.lastChannelId == "ch-42")
    #expect(loaded.railFocusByRow["continue"] == "tt123")

    var writtenStrings: [String: String] = [:]
    var writtenDicts: [String: [String: String]] = [:]
    ShellStateRestore.save(
        ShellStateSnapshot(place: "discover", iptvCategory: "news", lastChannelId: "x", railFocusByRow: ["a": "b"]),
        setString: { writtenStrings[$1] = $0 ?? "" },
        setDictionary: { writtenDicts[$1] = $0 }
    )
    #expect(writtenStrings[ShellStateRestore.placeKey] == "discover")
    #expect(writtenStrings[ShellStateRestore.iptvCategoryKey] == "news")
    #expect(writtenStrings[ShellStateRestore.lastChannelKey] == "x")
    #expect(writtenDicts[ShellStateRestore.railFocusKey]?["a"] == "b")
}

@Test func notingRailFocusBoundsMap() {
    var map: [String: String] = [:]
    for i in 0..<70 {
        map = ShellStateRestore.notingRailFocus(map, rowId: "r\(i)", itemId: "i\(i)")
    }
    #expect(map.count == 64)
    #expect(ShellStateRestore.railFocus(in: map, rowId: "r69") == "i69")
}
