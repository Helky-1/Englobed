import Foundation
import Testing
@testable import EnglobeDCore

@Test func timedLRUEvictsOldestWhenFull() {
    var clock = Date(timeIntervalSince1970: 1_000)
    var cache = TimedLRUCache<String, Int>(capacity: 2, ttl: 60) { clock }
    cache.insert(1, for: "a")
    cache.insert(2, for: "b")
    cache.insert(3, for: "c")
    #expect(cache.value(for: "a") == nil)
    #expect(cache.value(for: "b") == 2)
    #expect(cache.value(for: "c") == 3)
    #expect(cache.count == 2)
}

@Test func timedLRUExpiresAfterTTL() {
    var clock = Date(timeIntervalSince1970: 1_000)
    var cache = TimedLRUCache<String, String>(capacity: 4, ttl: 10) { clock }
    cache.insert("fresh", for: "k")
    #expect(cache.value(for: "k") == "fresh")
    clock = clock.addingTimeInterval(11)
    #expect(cache.value(for: "k") == nil)
    #expect(cache.count == 0)
}

@Test func timedLRUUpdateRefreshesTTLAndValue() {
    var clock = Date(timeIntervalSince1970: 1_000)
    var cache = TimedLRUCache<String, String>(capacity: 2, ttl: 10) { clock }
    cache.insert("v1", for: "k")
    clock = clock.addingTimeInterval(8)
    cache.insert("v2", for: "k")
    clock = clock.addingTimeInterval(8)
    #expect(cache.value(for: "k") == "v2")
    #expect(cache.count == 1)
}

@Test func timedLRUHitPromotesRecency() {
    var clock = Date(timeIntervalSince1970: 1_000)
    var cache = TimedLRUCache<String, Int>(capacity: 2, ttl: 60) { clock }
    cache.insert(1, for: "a")
    cache.insert(2, for: "b")
    #expect(cache.value(for: "a") == 1)
    cache.insert(3, for: "c")
    #expect(cache.value(for: "a") == 1)
    #expect(cache.value(for: "b") == nil)
    #expect(cache.value(for: "c") == 3)
}
