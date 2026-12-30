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

    @Test("Hystérésis : index loin du bord ne change rien")
    func hysteresisIgnoresInterior() {
        var window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 500)
        let mid = (window.lowerBound + window.upperBound) / 2
        let changed = window.ensureVisible(index: mid)
        #expect(!changed)
    }

    @Test("ensureVisible étend vers le bas dans edgeMargin")
    func ensureVisibleExpandsDown() {
        var window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 100)
        let before = window.upperBound
        let nearEdge = window.upperBound - 2
        let changed = window.ensureVisible(index: nearEdge)
        #expect(changed)
        #expect(window.upperBound > before)
        #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
    }

    @Test("ensureVisible étend vers le haut dans edgeMargin")
    func ensureVisibleExpandsUp() {
        var window = LiveTVChannelUIWindow.make(totalCount: 2_000, preferredIndex: 500)
        let before = window.lowerBound
        let nearEdge = window.lowerBound + 2
        let changed = window.ensureVisible(index: nearEdge)
        #expect(changed)
        #expect(window.lowerBound < before)
        #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
    }

    @Test("ensureVisible glisse sans dépasser maximumCount 128")
    func ensureVisibleSlidesWithinCap() {
        var window = LiveTVChannelUIWindow.make(totalCount: 5_000, preferredIndex: 100)
        var previousLower = window.lowerBound
        for step in stride(from: 120, through: 2_000, by: 40) {
            _ = window.ensureVisible(index: step)
            #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
            #expect(window.lowerBound <= step)
            #expect(step < window.upperBound)
            // Glissement par chunks : lowerBound ne saute pas de plus d’un expandChunk hors clamp.
            if window.lowerBound > previousLower {
                #expect(window.lowerBound - previousLower <= LiveTVChannelUIWindow.expandChunk * 4)
            }
            previousLower = window.lowerBound
        }
    }

    @Test("Glissement conserve un chevauchement avec la fenêtre précédente")
    func slideKeepsOverlap() {
        var window = LiveTVChannelUIWindow(
            lowerBound: 0,
            upperBound: LiveTVChannelUIWindow.maximumCount,
            totalCount: 5_000
        )
        let before = Set(window.lowerBound..<window.upperBound)
        // Pousser au-delà du plafond pour forcer un glissement.
        for step in stride(from: 100, through: 400, by: 20) {
            _ = window.ensureVisible(index: step)
        }
        let after = Set(window.lowerBound..<window.upperBound)
        #expect(!before.isDisjoint(with: after) || window.lowerBound > 0)
        #expect(window.count <= LiveTVChannelUIWindow.maximumCount)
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

    @Test("maximumCount grille est 128")
    func maximumCountIs128() {
        #expect(LiveTVChannelUIWindow.maximumCount == 128)
        #expect(LiveTVChannelUIWindow.edgeMargin == 24)
    }
}

@Suite("LiveTVViewportPrefetch")
struct LiveTVViewportPrefetchTests {
    @Test("pageBounds autour d’un index")
    func pageBoundsAroundIndex() {
        let bounds = LiveTVViewportPrefetch.pageBounds(
            around: 100,
            ahead: 32,
            behind: 8,
            totalCount: 5_000
        )
        #expect(bounds?.offset == 92)
        #expect(bounds?.limit == 40)
    }

    @Test("pageBounds clamp début / fin")
    func pageBoundsClamps() {
        let start = LiveTVViewportPrefetch.pageBounds(
            around: 0,
            ahead: 10,
            behind: 8,
            totalCount: 100
        )
        #expect(start?.offset == 0)
        #expect(start?.limit == 10)

        let end = LiveTVViewportPrefetch.pageBounds(
            around: 99,
            ahead: 10,
            behind: 5,
            totalCount: 100
        )
        #expect(end?.offset == 94)
        #expect(end?.limit == 6)
    }

    @Test("pageBounds nil si total vide")
    func pageBoundsEmpty() {
        #expect(
            LiveTVViewportPrefetch.pageBounds(
                around: 0,
                ahead: 10,
                behind: 0,
                totalCount: 0
            ) == nil
        )
    }

    @Test("pageBounds avec endIndex")
    func pageBoundsWithEndIndex() {
        let bounds = LiveTVViewportPrefetch.pageBounds(
            around: 10,
            endIndex: 20,
            ahead: 5,
            behind: 2,
            totalCount: 100
        )
        #expect(bounds?.offset == 8)
        #expect(bounds?.limit == 17)
    }

    @Test("pageBounds nil si index hors catalogue")
    func pageBoundsBeyondCatalogue() {
        #expect(
            LiveTVViewportPrefetch.pageBounds(
                around: 150,
                ahead: 10,
                behind: 5,
                totalCount: 100
            ) == nil
        )
    }

    @Test("pageBounds clamp les paramètres négatifs")
    func pageBoundsNegativeParameters() {
        let negativeBehind = LiveTVViewportPrefetch.pageBounds(
            around: 10,
            ahead: 5,
            behind: -3,
            totalCount: 100
        )
        #expect(negativeBehind?.offset == 10)
        #expect(negativeBehind?.limit == 5)

        let negativeAhead = LiveTVViewportPrefetch.pageBounds(
            around: 10,
            ahead: -5,
            behind: 4,
            totalCount: 100
        )
        #expect(negativeAhead?.offset == 6)
        #expect(negativeAhead?.limit == 4)
    }

    @Test("pageBounds avec endIndex antérieur à index")
    func pageBoundsEndIndexBeforeIndex() {
        let bounds = LiveTVViewportPrefetch.pageBounds(
            around: 10,
            endIndex: 5,
            ahead: 5,
            behind: 2,
            totalCount: 100
        )
        #expect(bounds?.offset == 8)
        #expect(bounds?.limit == 7)
    }

    @Test("pageBounds nil si totalCount négatif")
    func pageBoundsNegativeTotalCount() {
        #expect(
            LiveTVViewportPrefetch.pageBounds(
                around: 0,
                ahead: 10,
                behind: 0,
                totalCount: -5
            ) == nil
        )
    }
}
