import EnglobeDCore
import Testing

@Suite("LiveTVChannelUIWindow")
struct LiveTVChannelUIWindowTests {
    @Test("Sous softCap, couvre tout sans fenêtrage")
    func underSoftCapCoversAll() {
        let ids = (0..<200).map(String.init)
        let window = LiveTVChannelUIWindow.make(totalCount: ids.count, preferredIndex: 50)
        #expect(window.coversAll)
        #expect(window.lowerBound == 0)
        #expect(window.upperBound == 200)
        #expect(window.slice(from: ids) == ids)
    }

    @Test("Au-delà softCap, fenêtre initiale centrée sur le préféré")
    func overSoftCapCentersPreferred() {
        let total = 2_000
        let preferred = 1_000
        let window = LiveTVChannelUIWindow.make(totalCount: total, preferredIndex: preferred)
        #expect(!window.coversAll)
        #expect(window.count == LiveTVChannelUIWindow.initialCount)
        #expect(window.lowerBound <= preferred)
        #expect(window.upperBound > preferred)
        #expect(preferred - window.lowerBound <= LiveTVChannelUIWindow.initialCount / 2 + 1)
    }

    @Test("Préféré en tête : fenêtre collée au début")
    func preferredAtStart() {
        let window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 0)
        #expect(window.lowerBound == 0)
        #expect(window.upperBound == LiveTVChannelUIWindow.initialCount)
    }

    @Test("Préféré en queue : fenêtre collée à la fin")
    func preferredAtEnd() {
        let total = 2_000
        let window = LiveTVChannelUIWindow.make(totalCount: total, preferredIndex: total - 1)
        #expect(window.upperBound == total)
        #expect(window.lowerBound == total - LiveTVChannelUIWindow.initialCount)
    }

    @Test("ensureVisible étend vers le bas")
    func ensureVisibleExpandsDown() {
        var window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 100)
        let before = window.upperBound
        let nearEdge = window.upperBound - 2
        let changed = window.ensureVisible(index: nearEdge)
        #expect(changed)
        #expect(window.upperBound > before)
        #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
    }

    @Test("ensureVisible étend vers le haut")
    func ensureVisibleExpandsUp() {
        var window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 500)
        let before = window.lowerBound
        let nearEdge = window.lowerBound + 2
        let changed = window.ensureVisible(index: nearEdge)
        #expect(changed)
        #expect(window.lowerBound < before)
        #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
    }

    @Test("ensureVisible glisse sans dépasser maximumCount")
    func ensureVisibleSlidesWithinCap() {
        var window = LiveTVChannelUIWindow.make(totalCount: 5_000, preferredIndex: 100)
        for step in stride(from: 120, through: 2_000, by: 40) {
            _ = window.ensureVisible(index: step)
            #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
            #expect(window.lowerBound <= step)
            #expect(step < window.upperBound)
        }
    }

    @Test("absoluteIndexById fromPage")
    func absoluteIndexFromPage() {
        let window = LiveTVChannelUIWindow(lowerBound: 40, upperBound: 50, totalCount: 500)
        let page = (40..<50).map { "ch-\($0)" }
        let map = window.absoluteIndexById(fromPage: page)
        #expect(map["ch-40"] == 40)
        #expect(map["ch-49"] == 49)
        #expect(map.count == 10)
    }

    @Test("absoluteIndexById conserve les indices absolus")
    func absoluteIndexMap() {
        let ids = (0..<1_000).map { "ch-\($0)" }
        let window = LiveTVChannelUIWindow.make(totalCount: ids.count, preferredIndex: 400)
        let map = window.absoluteIndexById(from: ids)
        #expect(map.count == window.count)
        for (id, index) in map {
            #expect(ids[index] == id)
            #expect(index >= window.lowerBound)
            #expect(index < window.upperBound)
        }
    }

    @Test("slice vide si liste vide")
    func emptySlice() {
        let window = LiveTVChannelUIWindow.make(totalCount: 0, preferredIndex: nil)
        #expect(window.slice(from: []) == [])
        #expect(window.coversAll)
    }
}
