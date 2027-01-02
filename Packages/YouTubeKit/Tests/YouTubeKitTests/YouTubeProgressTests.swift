import Foundation
import Testing
@testable import YouTubeKit

private func progress(
    _ positionMs: Double,
    _ durationMs: Double = 120_000,
    updatedAt: TimeInterval = 1
) -> YouTubeProgress {
    YouTubeProgress(positionMs: positionMs, durationMs: durationMs, updatedAt: updatedAt)
}

@Test func progressResumesUnfinishedVideoAfterMinimumPosition() {
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(30_000)) == 30_000)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(4_999)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(0)) == nil)
}

@Test func progressDoesNotResumeCompletedOrInvalidVideo() {
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(114_000)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(120_000)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(30_000, 0)) == nil)
    #expect(YouTubeProgressPolicy.shouldStore(positionMs: -1, durationMs: 120_000) == false)
    #expect(YouTubeProgressPolicy.shouldStore(positionMs: .infinity, durationMs: 120_000) == false)
}

@Test func progressEvictsOldestEntriesAboveLimit() {
    let entries = [
        "a": progress(10_000, updatedAt: 1),
        "b": progress(20_000, updatedAt: 3),
        "c": progress(30_000, updatedAt: 2),
    ]

    let result = YouTubeProgressPolicy.evictingOldest(entries, limit: 2)

    #expect(result.count == 2)
    #expect(result["a"] == nil)
    #expect(result["b"] != nil)
    #expect(result["c"] != nil)
    #expect(YouTubeProgressPolicy.evictingOldest(entries, limit: 0).isEmpty)
}

@Test func progressCodableRoundTrip() throws {
    let original = progress(30_000, updatedAt: 123)
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(YouTubeProgress.self, from: data)

    #expect(decoded == original)
}

@Test func percentageIsClampedBetweenZeroAndHundred() {
    #expect(YouTubeProgressPolicy.percentage(positionMs: 30_000, durationMs: 120_000) == 25)
    #expect(YouTubeProgressPolicy.percentage(positionMs: 60_000, durationMs: 120_000) == 50)
    // Borné : une position au-delà de la durée ne dépasse pas 100.
    #expect(YouTubeProgressPolicy.percentage(positionMs: 150_000, durationMs: 120_000) == 100)
    // Invalide ou absent : nil (pas de barre affichée).
    #expect(YouTubeProgressPolicy.percentage(positionMs: 0, durationMs: 120_000) == nil)
    #expect(YouTubeProgressPolicy.percentage(positionMs: -5, durationMs: 120_000) == nil)
    #expect(YouTubeProgressPolicy.percentage(positionMs: 30_000, durationMs: 0) == nil)
    #expect(YouTubeProgressPolicy.percentage(positionMs: 30_000, durationMs: -1) == nil)
    #expect(YouTubeProgressPolicy.percentage(positionMs: .infinity, durationMs: 120_000) == nil)
    #expect(YouTubeProgressPolicy.percentage(positionMs: 30_000, durationMs: .nan) == nil)
}
