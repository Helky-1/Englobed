import Foundation
import Testing
@testable import IPTVKit

@Test func imageCacheKeyRoundsUpToPixelTier() {
    let url = URL(string: "http://cdn.example/logo.png")!
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 1) == 64)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 64) == 64)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 65) == 128)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 96) == 128)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 128) == 128)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 200) == 256)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 256) == 256)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 400) == 512)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 512) == 512)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: 960) == 512)
    #expect(ImageFetchPolicy.pixelTier(forMaxPixelSize: .nan) == 64)

    let small = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: 64)
    let mediumA = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: 100)
    let mediumB = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: 120)
    let large = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: 300)
    #expect(mediumA == mediumB)
    #expect(mediumA != small)
    #expect(large != mediumA)
    #expect(mediumA.hasPrefix("128|"))
    #expect(large.hasPrefix("512|"))

    let other = URL(string: "http://cdn.example/other.png")!
    #expect(ImageFetchPolicy.cacheKey(url: other, maxPixelSize: 100) != mediumA)
}

@Test func negativeImageCacheLastsTenMinutes() {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let expiry = ImageFetchPolicy.negativeExpiry(from: now)
    #expect(expiry.timeIntervalSince(now) == ImageFetchPolicy.negativeCacheTTL)
    #expect(ImageFetchPolicy.negativeCacheTTL == 600)
    #expect(ImageFetchPolicy.isNegativeCacheHit(expiry: expiry, now: now) == true)
    #expect(ImageFetchPolicy.isNegativeCacheHit(expiry: expiry, now: now.addingTimeInterval(599)) == true)
    #expect(ImageFetchPolicy.isNegativeCacheHit(expiry: expiry, now: now.addingTimeInterval(600)) == false)
    #expect(ImageFetchPolicy.isNegativeCacheHit(expiry: nil, now: now) == false)
}

@Test func imageInflightDedupCancelsWhenLastWaiterLeaves() {
    #expect(ImageFetchPolicy.inflightAction(existingWaiters: 0) == .start)
    #expect(ImageFetchPolicy.inflightAction(existingWaiters: 1) == .join)
    #expect(ImageFetchPolicy.inflightAction(existingWaiters: 3) == .join)
    #expect(ImageFetchPolicy.waiterCountAfterJoin(existing: nil) == 1)
    #expect(ImageFetchPolicy.waiterCountAfterJoin(existing: 1) == 2)
    #expect(ImageFetchPolicy.waiterCountAfterJoin(existing: 2) == 3)
    #expect(ImageFetchPolicy.waiterCountAfterLeave(existing: 3) == 2)
    #expect(ImageFetchPolicy.waiterCountAfterLeave(existing: 2) == 1)
    #expect(ImageFetchPolicy.waiterCountAfterLeave(existing: 1) == nil)
}

@Test func imageHostFetchIsCappedAtFour() {
    #expect(ImageFetchPolicy.maxConcurrentPerHost == 4)
    #expect(ImageFetchPolicy.requestTimeout == 10)
    #expect(ImageFetchPolicy.canStartHostFetch(inFlight: 0) == true)
    #expect(ImageFetchPolicy.canStartHostFetch(inFlight: 3) == true)
    #expect(ImageFetchPolicy.canStartHostFetch(inFlight: 4) == false)
    #expect(ImageFetchPolicy.canStartHostFetch(inFlight: 5) == false)
}

@Test func imageDiskCacheExpiresAfterSevenDays() {
    let stored = Date(timeIntervalSince1970: 1_700_000_000)
    let maxAge = ImageFetchPolicy.diskCacheMaxAge
    #expect(maxAge == 7 * 24 * 60 * 60)
    #expect(ImageFetchPolicy.diskEntryIsExpired(storedAt: stored, now: stored.addingTimeInterval(maxAge - 1)) == false)
    #expect(ImageFetchPolicy.diskEntryIsExpired(storedAt: stored, now: stored.addingTimeInterval(maxAge)) == true)
    let header = String(stored.timeIntervalSince1970)
    #expect(ImageFetchPolicy.storedAt(fromHeader: header) == stored)
    #expect(ImageFetchPolicy.storedAt(fromHeader: nil) == nil)
    #expect(ImageFetchPolicy.storedAt(fromHeader: "nope") == nil)
}
