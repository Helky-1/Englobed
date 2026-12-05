import Testing
@testable import EnglobeDCore

@Test func displayCriteriaWritesOnFirstLoad() {
    let next = DisplayCriteriaSnapshot(frameRate: 50, isHDR: false)
    #expect(DisplayCriteriaPolicy.shouldWrite(current: nil, next: next))
}

@Test func displayCriteriaSkipsIdentical() {
    let current = DisplayCriteriaSnapshot(frameRate: 50, isHDR: true)
    let next = DisplayCriteriaSnapshot(frameRate: 50, isHDR: true)
    #expect(!DisplayCriteriaPolicy.shouldWrite(current: current, next: next))
}

@Test func displayCriteriaWritesOnFrameRateChange() {
    let current = DisplayCriteriaSnapshot(frameRate: 50, isHDR: false)
    let next = DisplayCriteriaSnapshot(frameRate: 60, isHDR: false)
    #expect(DisplayCriteriaPolicy.shouldWrite(current: current, next: next))
}

@Test func displayCriteriaWritesOnDynamicRangeChange() {
    let current = DisplayCriteriaSnapshot(frameRate: 50, isHDR: false)
    let next = DisplayCriteriaSnapshot(frameRate: 50, isHDR: true)
    #expect(DisplayCriteriaPolicy.shouldWrite(current: current, next: next))
}

@Test func displayCriteriaStickyBlocksFrameRateChange() {
    let current = DisplayCriteriaSnapshot(frameRate: 50, isHDR: false)
    let next = DisplayCriteriaSnapshot(frameRate: 60, isHDR: false)
    #expect(!DisplayCriteriaPolicy.shouldWrite(current: current, next: next, stickySession: true))
}

@Test func displayCriteriaStickyBlocksDynamicRangeChange() {
    let current = DisplayCriteriaSnapshot(frameRate: 50, isHDR: false)
    let next = DisplayCriteriaSnapshot(frameRate: 50, isHDR: true)
    #expect(!DisplayCriteriaPolicy.shouldWrite(current: current, next: next, stickySession: true))
}

@Test func displayCriteriaStickyStillWritesFirstLoad() {
    let next = DisplayCriteriaSnapshot(frameRate: 50, isHDR: true)
    #expect(DisplayCriteriaPolicy.shouldWrite(current: nil, next: next, stickySession: true))
}
