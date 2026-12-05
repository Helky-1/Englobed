import Testing
@testable import EnglobeDCore

@Test func heroPaginationLabel() {
    #expect(HeroPagination.label(index: 2, count: 10) == "3 / 10")
    #expect(HeroPagination.label(index: 0, count: 1) == "1 / 1")
    #expect(HeroPagination.label(index: -1, count: 10) == nil)
    #expect(HeroPagination.label(index: 0, count: 0) == nil)
    #expect(HeroPagination.label(index: 10, count: 10) == nil)
}

@Test func heroPaginationNextWraps() {
    #expect(HeroPagination.nextIndex(current: 9, count: 10) == 0)
    #expect(HeroPagination.nextIndex(current: 0, count: 10) == 1)
    #expect(HeroPagination.nextIndex(current: 0, count: 0) == 0)
}
